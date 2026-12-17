"""Analysis session, multi-agent debate, and reasoning graph Pydantic v2 schemas."""

from collections import deque
from datetime import datetime
import math
import re
from typing import Any, Dict, List, Optional
from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.schemas.debate_events import _find_forbidden_keys, _normalize_payload_key

REASONING_GRAPH_SCHEMA_VERSION = "1.0.0"
_GRAPH_SEMVER_RE = re.compile(r"^\d+\.\d+\.\d+$")

ALLOWED_NODE_TYPES = frozenset({
    "symptom",
    "history",
    "lab",
    "risk",
    "evidence",
    "contradiction",
    "claim",
    "minority_opinion",
    "safety_warning",
    "consensus",
})

ALLOWED_RELATION_TYPES = frozenset({
    "supports",
    "contradicts",
    "derived_from",
    "contributes_to",
    "challenged_by",
    "resolved_by",
    "rebuts",
    "recalibrates",
    "synthesizes",
})


class AgentOutputResponse(BaseModel):
    """Structured output contract returned by an individual agent."""

    id: Optional[str] = None
    agent_role: str
    findings: str
    confidence: float = Field(..., ge=0.0, le=100.0)
    reasoning_chain: List[str] = Field(default_factory=list)
    evidence: List[str] = Field(default_factory=list)
    challenges: List[str] = Field(default_factory=list)
    metadata_payload: Dict[str, Any] = Field(default_factory=dict)
    created_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)


class ConsensusVerdictSchema(BaseModel):
    """Final consensus verdict reached by multi-agent debate protocol."""

    primary_risk_category: str
    overall_urgency: str  # "low", "moderate", "high", "immediate"
    consensus_confidence: float = Field(..., ge=0.0, le=100.0)
    summary: str


class GraphNode(BaseModel):
    """Reasoning graph node formatted for Flutter graphview."""

    id: str = Field(..., min_length=1)
    label: str
    type: str
    confidence: Optional[float] = Field(default=None, ge=0.0, le=100.0)
    confidence_source: Optional[str] = None
    agent_role: Optional[str] = None
    summary: Optional[str] = None
    status: Optional[str] = None
    provenance: Dict[str, Any] = Field(default_factory=dict)
    metadata: Dict[str, Any] = Field(default_factory=dict)

    @field_validator("type")
    @classmethod
    def validate_node_type(cls, value: str) -> str:
        if value not in ALLOWED_NODE_TYPES:
            raise ValueError(f"Unsupported graph node type '{value}'")
        return value

    @field_validator("confidence")
    @classmethod
    def validate_finite_confidence(cls, value: Optional[float]) -> Optional[float]:
        if value is not None and not math.isfinite(value):
            raise ValueError("Node confidence must be finite")
        return value


class GraphEdge(BaseModel):
    """Reasoning graph directed connection."""

    id: Optional[str] = None
    source: str = Field(..., min_length=1)
    target: str = Field(..., min_length=1)
    weight: Optional[float] = Field(default=None, ge=0.0, le=1.0)
    label: Optional[str] = None
    relation_type: str = "supports"
    evidence_references: List[str] = Field(default_factory=list)
    derivation_rule: Optional[str] = None

    @field_validator("relation_type")
    @classmethod
    def validate_relation_type(cls, value: str) -> str:
        if value not in ALLOWED_RELATION_TYPES:
            raise ValueError(f"Unsupported graph relation_type '{value}'")
        return value

    @field_validator("weight")
    @classmethod
    def validate_finite_weight(cls, value: Optional[float]) -> Optional[float]:
        if value is not None and not math.isfinite(value):
            raise ValueError("Edge weight must be finite")
        return value


class ReasoningGraphSchema(BaseModel):
    """Complete reasoning graph (validated DAG) with nodes and directed edges for Flutter graphview."""

    schema_version: str = Field(default=REASONING_GRAPH_SCHEMA_VERSION)
    graph_status: str = Field(default="complete")  # "complete", "partial", "failed"
    session_id: Optional[str] = None
    source_hash: Optional[str] = None
    root_node_id: Optional[str] = None
    nodes: List[GraphNode]
    edges: List[GraphEdge]
    debate_event_refs: List[Dict[str, Any]] = Field(default_factory=list)
    narrative_summary: Optional[str] = None
    epistemic_doubt_score: Optional[float] = Field(default=None, ge=0.0, le=1.0)
    generated_at: Optional[datetime] = None
    disclaimer: str = (
        "MedOracle is a decision-support assistant and does not provide clinical diagnosis. "
        "Consult a qualified healthcare professional."
    )

    @field_validator("schema_version")
    @classmethod
    def validate_schema_version(cls, value: str) -> str:
        if not _GRAPH_SEMVER_RE.match(value) or not value.startswith("1."):
            raise ValueError(f"Incompatible reasoning graph schema_version '{value}'; expected 1.x.x")
        return value

    @field_validator("epistemic_doubt_score")
    @classmethod
    def validate_finite_doubt(cls, value: Optional[float]) -> Optional[float]:
        if value is not None and not math.isfinite(value):
            raise ValueError("epistemic_doubt_score must be finite")
        return value

    @model_validator(mode="after")
    def validate_dag_integrity(self) -> "ReasoningGraphSchema":
        node_ids: set[str] = set()
        for node in self.nodes:
            if node.id in node_ids:
                raise ValueError(f"Duplicate graph node id: '{node.id}'")
            node_ids.add(node.id)
            if _find_forbidden_keys(node.metadata) or _find_forbidden_keys(node.provenance):
                raise ValueError("Graph node contains forbidden private reasoning keys")

        if self.root_node_id is not None and self.nodes and self.root_node_id not in node_ids:
            raise ValueError(f"Declared root_node_id '{self.root_node_id}' does not exist in nodes")

        edge_ids: set[str] = set()
        adj: Dict[str, List[str]] = {nid: [] for nid in node_ids}
        rev_adj: Dict[str, List[str]] = {nid: [] for nid in node_ids}
        in_degree: Dict[str, int] = {nid: 0 for nid in node_ids}

        for idx, edge in enumerate(self.edges):
            if edge.source not in node_ids:
                raise ValueError(f"Dangling edge source '{edge.source}' not found in nodes")
            if edge.target not in node_ids:
                raise ValueError(f"Dangling edge target '{edge.target}' not found in nodes")
            if edge.source == edge.target:
                raise ValueError(f"Self-loop edge detected on '{edge.source}'")
            eid = edge.id or f"edge:{idx}:{edge.source}->{edge.target}:{edge.relation_type}"
            if eid in edge_ids:
                raise ValueError(f"Duplicate graph edge id: '{eid}'")
            edge_ids.add(eid)
            edge.id = eid
            adj[edge.source].append(edge.target)
            rev_adj[edge.target].append(edge.source)
            in_degree[edge.target] += 1

        # Kahn's topological sort to prove DAG acyclicity
        queue = deque([nid for nid, deg in in_degree.items() if deg == 0])
        visited = 0
        while queue:
            curr = queue.popleft()
            visited += 1
            for nxt in adj[curr]:
                in_degree[nxt] -= 1
                if in_degree[nxt] == 0:
                    queue.append(nxt)
        if visited != len(node_ids):
            raise ValueError("Reasoning graph contains a cycle and violates DAG acyclicity")

        # Complete-graph connectivity & terminal sink invariant
        if self.graph_status == "complete" and self.nodes:
            if not self.root_node_id:
                raise ValueError("Complete reasoning graph must declare root_node_id")
            if adj[self.root_node_id]:
                raise ValueError("Terminal root_node_id cannot have outgoing edges")
            reachable: set[str] = {self.root_node_id}
            bfs = deque([self.root_node_id])
            while bfs:
                curr = bfs.popleft()
                for prev_node in rev_adj[curr]:
                    if prev_node not in reachable:
                        reachable.add(prev_node)
                        bfs.append(prev_node)
            if len(reachable) != len(node_ids):
                orphans = sorted(node_ids - reachable)
                raise ValueError(f"Complete reasoning graph has disconnected orphan nodes: {orphans}")
        return self


class AnalysisStartRequest(BaseModel):
    """Request payload to initiate a multi-agent analysis session."""

    symptom_report_id: Optional[str] = None
    include_latest_labs: bool = True
    include_medical_history: bool = True


class SymptomAgentTestRequest(BaseModel):
    """Request payload for standalone testing of the Symptom Specialist Agent."""

    symptoms: List[str] = Field(
        default=["chest_pain", "breathlessness", "sweating"],
        description="List of active canonical symptoms.",
    )
    severity: int = Field(default=8, ge=1, le=10, description="Severity on 1-10 scale.")
    duration_days: int = Field(default=2, ge=0, description="Duration of symptoms in days.")
    notes: Optional[str] = Field(
        default="Substernal pressure worsening on mild exertion, patient denies cough or fever.",
        description="Patient clinical narrative or physician notes.",
    )
    age: Optional[int] = Field(default=56, description="Patient age.")
    sex: Optional[str] = Field(default="male", description="Biological sex ('male' or 'female').")
    provider: Optional[str] = Field(default=None, description="Optional LLM provider ('mock', 'groq', 'gemini').")
    use_cache: bool = Field(default=True, description="Enable response caching.")


class MedicalHistoryAgentTestRequest(BaseModel):
    """Request payload for standalone testing of the Medical History Specialist Agent."""

    chronic_conditions: List[str] = Field(
        default=["hypertension", "type_2_diabetes", "hyperlipidemia"],
        description="Diagnosed pre-existing chronic conditions.",
    )
    current_medications: List[Dict[str, Any]] = Field(
        default=[
            {"name": "Metformin", "dosage": "500mg", "frequency": "twice daily"},
            {"name": "Lisinopril", "dosage": "10mg", "frequency": "once daily"},
            {"name": "Atorvastatin", "dosage": "20mg", "frequency": "once daily at bedtime"},
        ],
        description="Current prescriptions with dosages.",
    )
    family_history: List[Dict[str, Any]] = Field(
        default=[
            {"relative": "father", "condition": "myocardial_infarction", "age_at_onset": 52},
            {"relative": "mother", "condition": "type_2_diabetes", "age_at_onset": 60},
        ],
        description="Family pedigree records with condition and age at onset.",
    )
    past_surgeries: List[str] = Field(
        default=["appendectomy (2012)"],
        description="Past surgical history.",
    )
    allergies: List[str] = Field(
        default=["penicillin"],
        description="Known drug and environmental allergies.",
    )
    smoking_status: Optional[str] = Field(
        default="current_smoker",
        description="Smoking history ('never', 'former', 'current_smoker').",
    )
    activity_level: Optional[str] = Field(
        default="sedentary",
        description="Physical activity tier ('sedentary', 'low', 'moderate', 'high').",
    )
    notes: Optional[str] = Field(
        default="Patient diagnosed with hypertension 8 years ago; reports inconsistent medication compliance on weekends.",
        description="Clinical intake narrative or physician history notes.",
    )
    age: Optional[int] = Field(default=58, description="Patient age.")
    sex: Optional[str] = Field(default="male", description="Biological sex ('male' or 'female').")
    active_symptoms: Optional[List[str]] = Field(
        default=["chest_tightness", "fatigue"],
        description="Presenting symptoms for cross-examination.",
    )
    provider: Optional[str] = Field(default=None, description="Optional LLM provider ('mock', 'groq', 'gemini').")
    use_cache: bool = Field(default=True, description="Enable response caching.")


class LaboratoryAgentTestRequest(BaseModel):
    """Request payload for standalone testing of the Laboratory Biomarker Specialist Agent."""

    systolic_bp: Optional[float] = Field(default=142.0, ge=50, le=280, description="Systolic blood pressure (mmHg).")
    diastolic_bp: Optional[float] = Field(default=88.0, ge=30, le=180, description="Diastolic blood pressure (mmHg).")
    total_cholesterol_mg_dl: Optional[float] = Field(default=225.0, ge=50, le=600, description="Total serum cholesterol (mg/dL).")
    hdl_cholesterol_mg_dl: Optional[float] = Field(default=38.0, ge=10, le=150, description="High-density lipoprotein cholesterol (mg/dL).")
    ldl_cholesterol_mg_dl: Optional[float] = Field(default=145.0, ge=20, le=400, description="Low-density lipoprotein cholesterol (mg/dL).")
    triglycerides_mg_dl: Optional[float] = Field(default=210.0, ge=20, le=1500, description="Serum triglycerides (mg/dL).")
    fasting_blood_glucose_mg_dl: Optional[float] = Field(default=138.0, ge=30, le=600, description="Fasting plasma glucose (mg/dL).")
    hba1c_percent: Optional[float] = Field(default=7.4, ge=3.0, le=20.0, description="Glycated hemoglobin percentage (%).")
    serum_creatinine_mg_dl: Optional[float] = Field(default=1.1, ge=0.1, le=25.0, description="Serum creatinine (mg/dL).")
    estimated_gfr: Optional[float] = Field(default=72.0, ge=1.0, le=200.0, description="Estimated glomerular filtration rate (mL/min/1.73m2).")
    test_date: Optional[str] = Field(default="2026-10-15", description="Date of laboratory specimen collection.")
    age: Optional[int] = Field(default=58, description="Patient age.")
    sex: Optional[str] = Field(default="male", description="Biological sex ('male' or 'female').")
    provider: Optional[str] = Field(default=None, description="Optional LLM provider ('mock', 'groq', 'gemini').")
    use_cache: bool = Field(default=True, description="Enable response caching.")


class RiskPredictionAgentTestRequest(BaseModel):
    """Request payload for standalone testing of the Risk Prediction Ensemble Specialist Agent."""

    age: Optional[int] = Field(default=58, ge=1, le=120, description="Patient age.")
    sex: Optional[str] = Field(default="male", description="Biological sex ('male' or 'female').")
    clinical_scores: Optional[Dict[str, Any]] = Field(
        default={
            "framingham_risk_percent": 18.4,
            "framingham_risk_category": "moderate",
            "findrisc_score": 14,
            "findrisc_risk_category": "moderate",
            "ckd_epi_egfr": 72.0,
            "ckd_stage": "G2",
        },
        description="Deterministic clinical risk equation calculations.",
    )
    ml_predictions: Optional[Dict[str, Any]] = Field(
        default={
            "cardiovascular_risk_percent": 24.6,
            "cardiovascular_risk_category": "high",
            "diabetes_risk_percent": 38.2,
            "diabetes_risk_category": "moderate",
            "top_differential_conditions": [
                {"disease": "coronary_artery_disease", "probability": 0.42},
                {"disease": "essential_hypertension", "probability": 0.31},
                {"disease": "type_2_diabetes", "probability": 0.18},
            ],
        },
        description="Trained machine learning classifier risk predictions.",
    )
    agent_findings: Optional[Dict[str, Any]] = Field(
        default={
            "symptom_findings": "Subacute exertional chest tightness radiating to the left shoulder with associated dyspnea.",
            "medical_history_findings": "Premature paternal CAD history, 8-year history of essential hypertension, active 20 pack-year smoking.",
            "laboratory_findings": "AHA Stage 2 hypertension, atherogenic dyslipidemia (elevated LDL and TG, low HDL), elevated HbA1c (7.4%).",
        },
        description="Qualitative findings from upstream specialist agents.",
    )
    provider: Optional[str] = Field(default=None, description="Optional LLM provider ('mock', 'groq', 'gemini').")
    use_cache: bool = Field(default=True, description="Enable response caching.")


class ClinicalGraphPipelineTestRequest(BaseModel):
    """Request payload for testing the LangGraph multi-agent orchestration pipeline."""

    patient_demographics: Optional[Dict[str, Any]] = Field(
        default={"age": 58, "sex": "male"},
        description="Patient baseline demographics.",
    )
    symptoms_data: Optional[Dict[str, Any]] = Field(
        default={
            "symptoms": ["chest_pain", "breathlessness", "fatigue"],
            "severity": 8,
            "duration_days": 3,
            "notes": "Patient complains of heaviness in chest radiating to left arm, denies fever.",
        },
        description="Active symptom report and narrative.",
    )
    medical_history_data: Optional[Dict[str, Any]] = Field(
        default={
            "chronic_conditions": ["hypertension", "type_2_diabetes"],
            "current_medications": [{"name": "Lisinopril", "dosage": "10mg"}],
            "family_history": [{"relative": "father", "condition": "myocardial_infarction", "age_at_onset": 52}],
            "smoking_status": "current_smoker",
        },
        description="Medical, family, and pharmacological history.",
    )
    laboratory_data: Optional[Dict[str, Any]] = Field(
        default={
            "systolic_bp": 146.0,
            "diastolic_bp": 92.0,
            "total_cholesterol_mg_dl": 228.0,
            "hdl_cholesterol_mg_dl": 38.0,
            "fasting_blood_glucose_mg_dl": 142.0,
            "hba1c_percent": 7.5,
            "estimated_gfr": 74.0,
        },
        description="Laboratory biomarker panel.",
    )
    clinical_scores: Optional[Dict[str, Any]] = Field(
        default={
            "framingham_risk_percent": 19.2,
            "framingham_risk_category": "moderate",
            "findrisc_score": 15,
            "findrisc_risk_category": "high",
            "ckd_epi_egfr": 74.0,
        },
        description="Calculated deterministic clinical scores.",
    )
    ml_predictions: Optional[Dict[str, Any]] = Field(
        default={
            "cardiovascular_risk_percent": 26.5,
            "cardiovascular_risk_category": "high",
            "diabetes_risk_percent": 42.0,
            "top_differential_conditions": [
                {"disease": "coronary_artery_disease", "probability": 0.44},
            ],
        },
        description="Trained machine learning predictions.",
    )
    provider: Optional[str] = Field(default=None, description="Optional LLM provider ('mock', 'groq', 'gemini').")
    use_cache: bool = Field(default=True, description="Enable response caching.")


class ClinicalGraphPipelineTestResponse(BaseModel):
    """Response payload returned by the LangGraph multi-agent pipeline."""

    session_id: str
    status: str
    current_phase: str
    completed_at: Optional[str] = None
    agent_outputs: List[AgentOutputResponse] = Field(default_factory=list)
    symptom_output: Optional[Dict[str, Any]] = None
    medical_history_output: Optional[Dict[str, Any]] = None
    laboratory_output: Optional[Dict[str, Any]] = None
    risk_prediction_output: Optional[Dict[str, Any]] = None
    contradiction_result: Optional[Dict[str, Any]] = None
    debate_transcript: Optional[Dict[str, Any]] = None
    recalibration_result: Optional[Dict[str, Any]] = None
    consensus_resolution: Optional[Dict[str, Any]] = None
    audit_transcript: Optional[Dict[str, Any]] = None
    disease_trajectory: Optional[Dict[str, Any]] = None
    errors: List[str] = Field(default_factory=list)
    warnings: List[str] = Field(default_factory=list)




class AnalysisSessionStatusResponse(BaseModel):

    """Polling status schema for client progress indicators."""

    session_id: str
    status: str  # "pending", "running", "completed", "failed"
    current_phase: str
    progress_percent: int
    error_message: Optional[str] = None


class AnalysisSessionResponse(BaseModel):
    """Complete analysis session result including all agent outputs and debate."""

    id: str
    user_id: str
    symptom_report_id: Optional[str] = None
    status: str
    current_phase: str
    progress_percent: int
    consensus_verdict: Optional[Dict[str, Any]] = None
    debate_summary: Optional[Dict[str, Any]] = None
    disease_trajectory: Optional[Dict[str, Any]] = None
    counterfactuals: Optional[List[Dict[str, Any]]] = None
    reasoning_graph: Optional[Dict[str, Any]] = None
    recommended_specialty: Optional[str] = None
    error_message: Optional[str] = None
    completed_at: Optional[datetime] = None
    agent_outputs: List[AgentOutputResponse] = Field(default_factory=list)
    disclaimer: str = (
        "MedOracle is a decision-support assistant and does not provide clinical diagnosis. "
        "Consult a qualified healthcare professional."
    )
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


_SENSITIVE_TEXT_MARKERS = (
    "traceback (most recent call last)",
    "system_prompt:",
    "raw_llm_prompt:",
    "chain_of_thought:",
)

_FORBIDDEN_PII_AND_RAW_KEYS = frozenset({
    "patient_name",
    "full_name",
    "ssn",
    "cnic",
    "national_id",
    "phone_number",
    "email",
    "date_of_birth",
    "mrn",
    "medical_record_number",
    "raw_clinical_notes",
    "raw_note",
    "unfiltered_llm_output",
    "debug_trace",
    "environment_vars",
})


def _find_disallowed_export_keys(obj: Any) -> set[str]:
    matched = set(_find_forbidden_keys(obj))
    stack: list[Any] = [obj]
    while stack:
        curr = stack.pop()
        if isinstance(curr, dict):
            for k, v in curr.items():
                norm = _normalize_payload_key(k)
                if norm in _FORBIDDEN_PII_AND_RAW_KEYS:
                    matched.add(norm)
                if isinstance(v, (dict, list, tuple)):
                    stack.append(v)
        elif isinstance(curr, (list, tuple)):
            for item in curr:
                if isinstance(item, (dict, list, tuple)):
                    stack.append(item)
    return matched


def _contains_sensitive_text(obj: Any) -> bool:
    """Detect embedded stack traces or prompt dumps in string values."""
    stack: list[Any] = [obj]
    while stack:
        curr = stack.pop()
        if isinstance(curr, str):
            low = curr.lower()
            if any(m in low for m in _SENSITIVE_TEXT_MARKERS):
                return True
        elif isinstance(curr, dict):
            stack.extend(curr.values())
        elif isinstance(curr, (list, tuple)):
            stack.extend(curr)
    return False


class ExplainabilityExportRequest(BaseModel):
    """Standalone request payload to export a Flutter graphview reasoning graph (Step 13.1)."""

    session_id: Optional[str] = None
    agent_outputs: List[Dict[str, Any]] = Field(default_factory=list, max_length=20)
    contradiction_result: Optional[Dict[str, Any]] = None
    debate_transcript: Optional[Dict[str, Any]] = None
    recalibration_result: Optional[Dict[str, Any]] = None
    consensus_resolution: Optional[Dict[str, Any]] = None
    debate_event_refs: List[Dict[str, Any]] = Field(default_factory=list, max_length=500)

    @model_validator(mode="after")
    def validate_no_private_reasoning(self) -> "ExplainabilityExportRequest":
        for section in (
            self.agent_outputs,
            self.contradiction_result,
            self.debate_transcript,
            self.recalibration_result,
            self.consensus_resolution,
            self.debate_event_refs,
        ):
            if section is not None:
                forbidden = _find_disallowed_export_keys(section)
                if forbidden:
                    raise ValueError(
                        f"Export request contains forbidden internal reasoning, PII, or raw note keys: {sorted(forbidden)}"
                    )
                if _contains_sensitive_text(section):
                    raise ValueError("Export request contains disallowed debug or prompt text")
        return self


class ExplainabilityExportResponse(BaseModel):
    """Response payload wrapping the exported ReasoningGraphSchema and telemetry."""

    status: str = "success"
    execution_time_ms: float
    reasoning_graph: ReasoningGraphSchema


class AnalysisRunRequest(BaseModel):
    """Optional configuration for running an end-to-end patient analysis."""

    include_consensus: bool = True
    provider: Optional[str] = None


class AnalysisRunResponse(BaseModel):
    """Complete end-to-end assessment bundle persisted to AnalysisSession."""

    session_id: str
    status: str
    urgency_level: str = "routine"
    consensus_score: Optional[float] = None
    has_minority_dissent: bool = False
    patient_assessment: Optional[Dict[str, Any]] = None
    consensus_verdict: Optional[Dict[str, Any]] = None
    debate_summary: Optional[Dict[str, Any]] = None
    reasoning_graph: Optional[Dict[str, Any]] = None
    disease_trajectory: Optional[Dict[str, Any]] = None
    counterfactuals: Optional[List[Dict[str, Any]]] = None
    recommended_specialty: Optional[str] = None
    doctor_recommendations: List[Dict[str, Any]] = Field(default_factory=list)
    emergency_warning: Optional[str] = None
    error_message: Optional[str] = None
    agent_outputs: List[Dict[str, Any]] = Field(default_factory=list)
    created_at: datetime
    completed_at: Optional[datetime] = None
    disclaimer: str = (
        "MedOracle is a clinical decision-support prototype and does NOT provide a medical diagnosis. "
        "Consult a qualified healthcare professional."
    )


class AnalysisHistoryItem(BaseModel):
    """Summary entry for a persisted patient analysis session."""

    session_id: str
    status: str
    urgency_level: str = "routine"
    consensus_score: Optional[float] = None
    primary_condition: Optional[str] = None
    recommended_specialty: Optional[str] = None
    created_at: datetime
    completed_at: Optional[datetime] = None


class AnalysisStartRequest(BaseModel):
    """Request payload for asynchronous LangGraph analysis dispatch (Step 17.1)."""

    symptom_report_id: Optional[str] = None
    include_latest_labs: bool = True
    include_medical_history: bool = True
    include_consensus: bool = True
    provider: Optional[str] = None


class AnalysisStartResponse(BaseModel):
    """202 Accepted response returned when queuing an asynchronous analysis."""

    session_id: str
    status: str = "queued"
    dispatch_mode: str
    distributed_worker: bool = False
    task_id: Optional[str] = None
    created_at: datetime
    estimated_duration_seconds: int = 12


class AnalysisStatusResponse(BaseModel):
    """Polling response for tracking background analysis session progress (Step 17.1)."""

    session_id: str
    status: str
    current_phase: str
    progress_percent: int = Field(..., ge=0, le=100)
    error: Optional[str] = None
    updated_at: Optional[datetime] = None


class AnalysisDebateResponse(BaseModel):
    """Turn-by-turn debate transcript and event log for an AnalysisSession (Step 17.2)."""

    session_id: str
    status: str
    debate_rounds_count: int = 0
    has_minority_dissent: bool = False
    transcript: Optional[Any] = None
    contradiction_result: Optional[Dict[str, Any]] = None
    recalibration_result: Optional[Dict[str, Any]] = None
    events: List[Dict[str, Any]] = Field(default_factory=list)
    disclaimer: str = (
        "MedOracle is a clinical decision-support prototype and does NOT provide a medical diagnosis. "
        "Consult a qualified healthcare professional."
    )


class AnalysisCounterfactualResponse(BaseModel):
    """Persisted counterfactual lifestyle simulation scenarios for an AnalysisSession (Step 17.2)."""

    session_id: str
    status: str
    counterfactuals: List[Dict[str, Any]] = Field(default_factory=list)
    scenario_count: int = 0
    disease_trajectory: Optional[Dict[str, Any]] = None
    disclaimer: str = (
        "MedOracle counterfactual simulations are heuristic projections for decision support, "
        "not a medical diagnosis."
    )
