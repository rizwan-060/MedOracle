"""Pydantic v2 schemas for Step 13.3 Counterfactual Lifestyle Simulator."""

from datetime import datetime, timezone
from typing import Any, Dict, List, Optional
from pydantic import BaseModel, ConfigDict, Field


class InterventionSpec(BaseModel):
    """Single hypothetical lifestyle intervention to evaluate against a baseline trajectory."""

    intervention_type: str = Field(
        ...,
        min_length=1,
        description=(
            "Intervention identifier: 'physical_activity', 'smoking_cessation', "
            "'dietary_modification', or 'sleep_consistency'."
        ),
    )
    parameters: Dict[str, Any] = Field(default_factory=dict)
    notes: Optional[str] = None


class InterventionEvaluation(BaseModel):
    """Scientific evaluation and provenance of a single hypothetical intervention."""

    intervention_type: str
    status: str  # "applied", "unsupported", "not_applicable", "invalid"
    supported: bool
    monthly_drift_adjustment: Optional[float] = None
    evidence_reference: Optional[str] = None
    evidence_strength: Optional[str] = None  # "guideline_consensus", "observational_limited", "insufficient"
    assumptions: List[str] = Field(default_factory=list)
    reason: Optional[str] = None


class CounterfactualHorizonComparison(BaseModel):
    """Baseline vs. counterfactual comparison at a single forecast horizon."""

    horizon_days: int = Field(..., gt=0)
    horizon_label: str
    baseline_risk_percent: Optional[float] = Field(default=None, ge=0.0, le=100.0)
    counterfactual_risk_percent: Optional[float] = Field(default=None, ge=0.0, le=100.0)
    delta_risk_percent: Optional[float] = None  # counterfactual - baseline (negative = projected reduction)
    baseline_lower_percent: Optional[float] = Field(default=None, ge=0.0, le=100.0)
    baseline_upper_percent: Optional[float] = Field(default=None, ge=0.0, le=100.0)
    counterfactual_lower_percent: Optional[float] = Field(default=None, ge=0.0, le=100.0)
    counterfactual_upper_percent: Optional[float] = Field(default=None, ge=0.0, le=100.0)


class CounterfactualSimulationResult(BaseModel):
    """Complete counterfactual lifestyle simulation result with provenance and uncertainty."""

    scenario_id: str
    baseline_forecast_id: Optional[str] = None
    patient_id: Optional[str] = None
    analysis_session_id: Optional[str] = None
    disease_domain: str = "cardiovascular"
    status: str  # "completed", "partial_unsupported", "unsupported", "insufficient_baseline_data"
    model_version: str
    is_clinically_validated: bool = False
    effect_unit: str = "risk_percentage_points_per_30d_heuristic"
    baseline_direction: str
    counterfactual_direction: str
    interventions_evaluated: List[InterventionEvaluation] = Field(default_factory=list)
    horizon_comparisons: List[CounterfactualHorizonComparison] = Field(default_factory=list)
    preserved_safety_warnings: List[Dict[str, Any]] = Field(default_factory=list)
    assumptions: List[str] = Field(default_factory=list)
    limitations: List[str] = Field(default_factory=list)
    evidence_references: List[str] = Field(default_factory=list)
    epistemic_doubt_score: float = Field(default=0.0, ge=0.0, le=1.0)
    disclaimer: str = (
        "MedOracle Counterfactual Simulator explores hypothetical lifestyle scenarios for "
        "educational decision support only. Simulated differences are heuristic projections, "
        "do NOT establish clinical causation, and do NOT guarantee disease prevention or recovery."
    )
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

    model_config = ConfigDict(from_attributes=True)


class CounterfactualSimulateRequest(BaseModel):
    """API request to run and persist a counterfactual lifestyle scenario."""

    baseline_forecast_id: Optional[str] = None
    analysis_session_id: Optional[str] = None
    disease_domain: str = Field(default="cardiovascular")
    current_risk_percent: Optional[float] = Field(default=None, ge=0.0, le=100.0)
    horizons_days: List[int] = Field(default_factory=lambda: [30, 180, 365])
    interventions: List[InterventionSpec] = Field(..., min_length=1, max_length=10)
    lab_history: Optional[List[Dict[str, Any]]] = None
    symptom_history: Optional[List[Dict[str, Any]]] = None
    medical_history_data: Optional[Dict[str, Any]] = None
    consensus_resolution: Optional[Dict[str, Any]] = None
    epistemic_doubt_score: Optional[float] = Field(default=None, ge=0.0, le=1.0)


class CounterfactualSimulateResponse(BaseModel):
    """API response wrapper for counterfactual scenario simulation."""

    status: str = "success"
    scenario: CounterfactualSimulationResult
    persisted: bool = False
    execution_time_ms: float = 0.0

