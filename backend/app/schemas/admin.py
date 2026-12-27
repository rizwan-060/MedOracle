"""Pydantic v2 schemas for Admin Panel APIs (Step 16)."""

from datetime import datetime
from typing import Any, Dict, List, Literal, Optional
from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.schemas.doctor import DoctorResponse


class AdminAuditLogEntry(BaseModel):
    """Immutable audit log entry returned by admin audit endpoints (no patient PII)."""

    id: str
    admin_user_id: str
    action: str
    target_type: str
    target_id: str | None = None
    details: Dict[str, Any] = Field(default_factory=dict)
    outcome: Literal["success", "failure"] | str = "success"
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class AdminAuditLogListResponse(BaseModel):
    """Paginated list of admin audit log entries."""

    items: List[AdminAuditLogEntry]
    total: int
    limit: int
    offset: int
    has_more: bool


class AdminOverviewResponse(BaseModel):
    """System health, session metrics, and recent audit activity for admin overview."""

    api_status: str
    db_status: str
    redis_status: str
    celery_status: str
    active_sessions: int
    stuck_sessions: int
    flagged_sessions: int
    llm_error_rate: float
    recent_audit_logs: List[AdminAuditLogEntry]


class DbIntegritySummary(BaseModel):
    """Read-only integrity summary of orphan or inconsistent records (Step 16.2)."""

    sessions_missing_user: int = 0
    agent_outputs_missing_session: int = 0
    risk_results_unlinked_session: int = 0
    completed_sessions_missing_verdict: int = 0
    sessions_with_stale_graph_hash: int = 0
    doctors_invalid_coordinates: int = 0
    total_anomalies: int = 0


class AdminDbHealthResponse(BaseModel):
    """Database, Alembic revision, integrity, and cache health diagnostics (Step 16.2)."""

    db_connected: bool
    alembic_current_revision: str | None = None
    alembic_head_revision: str | None = None
    alembic_up_to_date: bool
    timeout_minutes: int
    stuck_sessions_count: int
    integrity_summary: DbIntegritySummary
    cache_stats: Dict[str, Any]
    redis_store_health: Dict[str, Any]


class RepairSessionsRequest(BaseModel):
    """Request payload for repairing stuck running analysis sessions (Step 16.2)."""

    timeout_minutes: int = Field(default=15, ge=1, le=10080)
    dry_run: bool = True
    invalidate_stale_hashes: bool = True


class RepairSessionsResponse(BaseModel):
    """Result of stuck analysis session repair or dry-run preview (Step 16.2)."""

    dry_run: bool
    timeout_minutes: int
    repaired_count: int
    repaired_session_ids: List[str]
    stale_hashes_invalidated: int
    audit_log_id: str


class CacheFlushRequest(BaseModel):
    """Request payload for scoped or full application cache flush (Step 16.2)."""

    prefix: str | None = Field(default=None, max_length=200)


class CacheFlushResponse(BaseModel):
    """Result of admin cache flush operation (Step 16.2)."""

    status: str
    backend: str
    pattern: str
    keys_deleted: int
    audit_log_id: str


class AdminUserSummary(BaseModel):
    """Admin-facing user summary without secrets or password hashes (Step 16.3)."""

    id: str
    email: str
    full_name: str
    role: str
    is_active: bool
    is_verified: bool
    is_admin: bool
    assessment_count: int = 0
    created_at: datetime
    updated_at: datetime


class AdminUserListResponse(BaseModel):
    """Paginated list of user summaries for admin management (Step 16.3)."""

    items: List[AdminUserSummary]
    total: int
    limit: int
    offset: int
    has_more: bool


class AdminUserUpdateRequest(BaseModel):
    """Request payload for toggling user activation or verification flags (Step 16.3)."""

    is_active: Optional[bool] = None
    is_verified: Optional[bool] = None

    @model_validator(mode="after")
    def validate_non_empty_patch(self) -> "AdminUserUpdateRequest":
        if self.is_active is None and self.is_verified is None:
            raise ValueError("At least one of 'is_active' or 'is_verified' must be provided.")
        return self


class AdminDoctorListResponse(BaseModel):
    """Paginated list of doctor directory entries for admin curation (Step 16.3)."""

    items: List[DoctorResponse]
    total: int
    limit: int
    offset: int
    has_more: bool


class AdminDoctorVerifyRequest(BaseModel):
    """Permitted fields for admin clinician verification and curation (Step 16.3)."""

    specialty: Optional[str] = Field(None, min_length=1, max_length=100)
    hospital_clinic: Optional[str] = Field(None, min_length=1, max_length=255)
    city: Optional[str] = Field(None, min_length=1, max_length=100)
    area: Optional[str] = Field(None, min_length=1, max_length=150)
    latitude: Optional[float] = Field(None, ge=-90.0, le=90.0)
    longitude: Optional[float] = Field(None, ge=-180.0, le=180.0)
    is_verified: Optional[bool] = None
    is_active: Optional[bool] = None


class AdminDoctorPurgeSyntheticResponse(BaseModel):
    """Result of purging synthetic doctor directory records (Step 16.3)."""

    deleted_count: int
    audit_log_id: str


class AdminDoctorImportRequest(BaseModel):
    """Batch JSON import payload for doctor directory entries (Step 16.3)."""

    doctors: List[Dict[str, Any]] = Field(..., min_length=1, max_length=1000)


class AdminDoctorImportError(BaseModel):
    """Per-row validation error during batch doctor import."""

    index: int
    id: str | None = None
    error: str


class AdminDoctorImportResponse(BaseModel):
    """Summary of validated batch doctor import (Step 16.3)."""

    inserted: int
    updated: int
    skipped: int
    failed: int
    errors: List[AdminDoctorImportError] = Field(default_factory=list)
    audit_log_id: str


class FlaggedSessionItem(BaseModel):
    """Pseudonymous summary of a flagged clinical analysis session (Step 16.4)."""

    session_id: str
    patient_ref: str
    status: str
    current_phase: str
    urgency_level: str
    consensus_score: Optional[float] = None
    has_minority_dissent: bool
    epistemic_doubt_score: Optional[float] = None
    safety_warnings_count: int = 0
    flag_reasons: List[str] = Field(default_factory=list)
    created_at: datetime
    updated_at: datetime


class FlaggedSessionListResponse(BaseModel):
    """Paginated queue of flagged analysis sessions without patient PII (Step 16.4)."""

    items: List[FlaggedSessionItem]
    total: int
    limit: int
    offset: int
    has_more: bool


class AdminAgentOutputItem(BaseModel):
    """Sanitized AgentOutput record for clinical safety audit (Step 16.4)."""

    id: str
    agent_role: str
    round_number: int
    target_agent_role: Optional[str] = None
    findings: str
    confidence: float
    confidence_delta: float
    reasoning_chain: List[Any] = Field(default_factory=list)
    evidence: List[Any] = Field(default_factory=list)
    challenges: List[Any] = Field(default_factory=list)
    metadata_payload: Dict[str, Any] = Field(default_factory=dict)
    created_at: datetime


class AdminDebateEventItem(BaseModel):
    """Sanitized DebateEventRecord entry for clinical safety audit (Step 16.4)."""

    id: str
    sequence_number: int
    event_type: str
    agent_role: Optional[str] = None
    target_agent_role: Optional[str] = None
    round_number: Optional[int] = None
    claim_id: Optional[str] = None
    status: str
    evidence_references: List[str] = Field(default_factory=list)
    payload: Dict[str, Any] = Field(default_factory=dict)
    created_at: datetime


class SessionAuditDetailResponse(BaseModel):
    """Read-only pseudonymous clinical safety audit bundle for an analysis session (Step 16.4)."""

    session_id: str
    patient_ref: str
    status: str
    current_phase: str
    urgency_level: str
    consensus_score: Optional[float] = None
    debate_rounds_count: int
    has_minority_dissent: bool
    recommended_specialty: Optional[str] = None
    error_message: Optional[str] = None
    agent_outputs: List[AdminAgentOutputItem] = Field(default_factory=list)
    debate_events: List[AdminDebateEventItem] = Field(default_factory=list)
    reasoning_graph: Optional[Dict[str, Any]] = None
    consensus_verdict: Optional[Dict[str, Any]] = None
    debate_summary: Optional[Dict[str, Any]] = None
    created_at: datetime
    completed_at: Optional[datetime] = None


class TrajectoryDomainCalibrationItem(BaseModel):
    """Aggregated calibration drift metrics for a single disease domain or model version."""

    key: str
    forecast_count: int
    observation_count: int
    mean_predicted_risk_percent: Optional[float] = None
    mean_observed_risk_percent: Optional[float] = None
    mean_absolute_error_percent: Optional[float] = None
    signed_bias_percent: Optional[float] = None
    positive_outcome_rate: Optional[float] = None


class TrajectoryCalibrationResponse(BaseModel):
    """Aggregated read-only comparison of trajectory forecasts vs. observed outcomes (Step 16.4)."""

    total_forecasts: int
    forecasts_with_observations: int
    total_observations: int
    paired_risk_observations: int
    mean_predicted_risk_percent: Optional[float] = None
    mean_observed_risk_percent: Optional[float] = None
    mean_absolute_error_percent: Optional[float] = None
    signed_bias_percent: Optional[float] = None
    positive_outcome_rate: Optional[float] = None
    mean_epistemic_doubt_score: Optional[float] = None
    is_clinically_validated: bool = False
    by_domain: List[TrajectoryDomainCalibrationItem] = Field(default_factory=list)
    by_model_version: List[TrajectoryDomainCalibrationItem] = Field(default_factory=list)


class CounterfactualsSummaryResponse(BaseModel):
    """Aggregated read-only counterfactual scenario oversight summary (Step 16.4)."""

    total_scenarios: int
    is_clinically_validated: bool = False
    status_breakdown: Dict[str, int] = Field(default_factory=dict)
    domain_breakdown: Dict[str, int] = Field(default_factory=dict)
    intervention_counts: Dict[str, int] = Field(default_factory=dict)
    unsupported_intervention_counts: Dict[str, int] = Field(default_factory=dict)
    scenarios_with_safety_warnings: int = 0
    total_preserved_safety_warnings: int = 0
    mean_epistemic_doubt_score: Optional[float] = None


class AdminTrainedModelItem(BaseModel):
    """Registered ML model entry in the admin model registry view (Step 16.5)."""

    id: str
    name: str
    version: str
    target_disease: str
    algorithm: str
    dataset_source: str
    artifact_path: str
    metrics: Dict[str, Any] = Field(default_factory=dict)
    feature_names: List[Any] = Field(default_factory=list)
    is_active: bool
    created_at: datetime
    updated_at: datetime


class AdminDiagnosticFeedbackItem(BaseModel):
    """Pseudonymous clinician-verified diagnostic feedback item (Step 16.5)."""

    id: str
    patient_ref: str
    analysis_session_id: Optional[str] = None
    target_disease: str
    predicted_label: Optional[str] = None
    ground_truth_label: str
    confidence_at_prediction: Optional[float] = None
    clinician_notes: Optional[str] = None
    is_used_for_retraining: bool
    created_at: datetime


class AdminMlModelsResponse(BaseModel):
    """Combined ML model registry and diagnostic feedback review queue (Step 16.5)."""

    models: List[AdminTrainedModelItem]
    feedback_queue: List[AdminDiagnosticFeedbackItem]
    feedback_total: int
    pending_feedback_count: int


class AdminModelActivateResponse(BaseModel):
    """Result of activating a trained ML model version (Step 16.5)."""

    model: AdminTrainedModelItem
    audit_log_id: str


class AdminMlRetrainRequest(BaseModel):
    """Request to trigger active-learning model retraining (Step 16.5)."""

    target_disease: Literal["cardiovascular", "cardio", "diabetes", "symptoms", "all"] = "all"
    min_samples: int = Field(default=1, ge=1, le=10000)
    dry_run: bool = False


class AdminMlRetrainTargetResult(BaseModel):
    """Outcome for a single disease domain in a retraining run."""

    target_disease: str
    status: str
    promoted: bool = False
    samples_used: int = 0
    new_version: Optional[str] = None
    message: str


class AdminMlRetrainResponse(BaseModel):
    """Audited response for ML retraining invocation (Step 16.5)."""

    dry_run: bool
    results: List[AdminMlRetrainTargetResult]
    audit_log_id: str


class AdminNlpSuggestedMatch(BaseModel):
    canonical_symptom: str
    similarity_score: float
    reference_phrase: str


class AdminNlpUnmappedPhraseItem(BaseModel):
    phrase: str
    occurrence_count: int
    first_seen: str
    last_seen: str
    suggested_matches: List[AdminNlpSuggestedMatch] = Field(default_factory=list)


class AdminNlpUnmappedPhrasesResponse(BaseModel):
    total_unmapped: int
    unmapped_phrases: List[AdminNlpUnmappedPhraseItem]
    total_dynamic_synonyms: int


class AdminNlpSynonymReviewRequest(BaseModel):
    """Approve or reject a candidate symptom synonym phrase (Step 16.5)."""

    phrase: str = Field(..., min_length=1, max_length=200)
    action: Literal["approve", "reject"] = "approve"
    canonical_symptom: Optional[str] = Field(default=None, min_length=1, max_length=100)
    clinical_notes: Optional[str] = Field(default=None, max_length=500)

    @model_validator(mode="after")
    def validate_approval_fields(self) -> "AdminNlpSynonymReviewRequest":
        if self.action == "approve" and not (self.canonical_symptom and self.canonical_symptom.strip()):
            raise ValueError("'canonical_symptom' is required when action='approve'.")
        return self


class AdminNlpSynonymReviewResponse(BaseModel):
    status: str
    action: Literal["approve", "reject"]
    phrase: str
    canonical_symptom: Optional[str] = None
    total_dynamic_synonyms: int
    audit_log_id: str


class AdminLlmProviderTelemetry(BaseModel):
    available: bool
    requests: int = 0
    errors: int = 0
    rate_limits: int = 0
    total_tokens: int = 0
    avg_latency_ms: float = 0.0


class AdminLlmTelemetryResponse(BaseModel):
    """Aggregated LLM volume, latency, error, fallback, and rate-limit telemetry (Step 16.5)."""

    configured_default: str
    cache_backend: str
    cache_enabled: bool
    total_requests: int
    cache_hits: int
    cache_hit_rate: float
    total_errors: int
    error_rate: float
    fallback_count: int
    rate_limit_count: int
    avg_latency_ms: float
    total_tokens: int
    providers: Dict[str, AdminLlmProviderTelemetry]


class AdminWorkerItem(BaseModel):
    """Registered or live execution worker summary (Step 16.6)."""

    worker_id: str
    runtime_type: Literal["celery", "langgraph", "mpi4py"]
    status: str
    active_tasks: int = 0
    reserved_tasks: int = 0
    last_heartbeat: Optional[datetime] = None
    metadata: Dict[str, Any] = Field(default_factory=dict)


class AdminWorkersResponse(BaseModel):
    """Worker fleet and runtime telemetry overview (Step 16.6)."""

    workers: List[AdminWorkerItem]
    celery_health: Dict[str, Any]
    active_jobs_count: int
    pending_jobs_count: int
    supported_runtimes: List[str] = Field(default_factory=lambda: ["celery", "langgraph", "mpi4py"])
    mpi4py_configured: bool = False


class WorkerDagNodeData(BaseModel):
    label: str
    node_type: str
    status: str
    confidence: Optional[float] = None
    round_number: Optional[int] = None
    details: Dict[str, Any] = Field(default_factory=dict)


class WorkerDagNode(BaseModel):
    """React Flow compatible node in a job execution DAG (Step 16.6)."""

    id: str
    type: str = "default"
    position: Dict[str, float]
    data: WorkerDagNodeData


class WorkerDagEdge(BaseModel):
    """React Flow compatible directed edge in a job execution DAG (Step 16.6)."""

    id: str
    source: str
    target: str
    animated: bool = False
    label: Optional[str] = None


class AdminWorkerJobDagResponse(BaseModel):
    """Execution DAG nodes and edges for a specific analysis job (Step 16.6)."""

    job_id: str
    patient_ref: str
    status: str
    current_phase: str
    progress_percent: int
    runtime_type: Literal["celery", "langgraph", "mpi4py"] = "langgraph"
    nodes: List[WorkerDagNode]
    edges: List[WorkerDagEdge]
    created_at: datetime
    updated_at: datetime
    completed_at: Optional[datetime] = None
