"""Counterfactual Lifestyle Simulator API Router (Step 13.3)."""

import logging
import time
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.agents.counterfactual_agent import CounterfactualAgent
from app.core.security import get_current_user
from app.database.models import User
from app.database.repositories import (
    CounterfactualScenarioRepository,
    LabResultRepository,
    MedicalHistoryRepository,
    SymptomReportRepository,
    TrajectoryForecastRepository,
)
from app.database.session import get_db
from app.schemas.counterfactual import (
    CounterfactualSimulateRequest,
    CounterfactualSimulateResponse,
    CounterfactualSimulationResult,
)
from app.schemas.trajectory import DiseaseTrajectoryResult

logger = logging.getLogger("api.counterfactual")

router = APIRouter(prefix="/counterfactual", tags=["Counterfactual Lifestyle Simulator"])


@router.post(
    "/simulate",
    response_model=CounterfactualSimulateResponse,
    summary="Simulate hypothetical lifestyle interventions against a baseline trajectory",
)
def simulate_counterfactual_scenario(
    payload: CounterfactualSimulateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> CounterfactualSimulateResponse:
    """Reuse an owned baseline trajectory (or generate one via Step 13.2) and simulate lifestyle changes."""
    t0 = time.perf_counter()
    target_user_id = current_user.id

    baseline_forecast: Optional[DiseaseTrajectoryResult] = None
    persisted_baseline_id: Optional[str] = None
    if payload.baseline_forecast_id:
        rec = TrajectoryForecastRepository(db).get_by_id(payload.baseline_forecast_id)
        if rec is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Baseline forecast '{payload.baseline_forecast_id}' not found.",
            )
        if rec.user_id != target_user_id:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Forbidden: Cannot simulate against another user's baseline forecast.",
            )
        baseline_forecast = DiseaseTrajectoryResult.model_validate(rec.forecast_payload)
        persisted_baseline_id = rec.id

    lab_history = payload.lab_history
    if baseline_forecast is None and lab_history is None:
        db_labs = LabResultRepository(db).list_by_user_id(target_user_id, limit=50)
        lab_history = [
            {
                "id": r.id,
                "test_date": r.test_date.isoformat() if r.test_date else r.created_at.isoformat(),
                "biomarkers": r.biomarkers or {},
            }
            for r in db_labs
        ]

    symptom_history = payload.symptom_history
    if baseline_forecast is None and symptom_history is None:
        db_syms = SymptomReportRepository(db).list_by_user_id(target_user_id, limit=50)
        symptom_history = [
            {
                "id": r.id,
                "created_at": r.created_at.isoformat(),
                "severity_self_rating": r.severity_self_rating,
            }
            for r in db_syms
        ]

    med_history = payload.medical_history_data
    if med_history is None:
        db_hist = MedicalHistoryRepository(db).get_latest_by_user_id(target_user_id)
        if db_hist:
            med_history = {
                "chronic_conditions": db_hist.chronic_conditions or [],
                "current_medications": db_hist.current_medications or [],
                "notes": db_hist.notes or "",
            }

    agent = CounterfactualAgent()
    result = agent.simulate_scenarios(
        interventions=payload.interventions,
        baseline_forecast=baseline_forecast,
        patient_id=target_user_id,
        analysis_session_id=payload.analysis_session_id,
        lab_history=lab_history,
        symptom_history=symptom_history,
        medical_history_data=med_history,
        consensus_resolution=payload.consensus_resolution,
        horizons_days=payload.horizons_days,
        disease_domain=payload.disease_domain,
        current_risk_percent=payload.current_risk_percent,
        epistemic_doubt_score=payload.epistemic_doubt_score,
    )

    repo = CounterfactualScenarioRepository(db)
    repo.create(
        scenario_id=result.scenario_id,
        user_id=target_user_id,
        baseline_forecast_id=persisted_baseline_id,
        analysis_session_id=payload.analysis_session_id,
        disease_domain=payload.disease_domain,
        status=result.status,
        model_version=result.model_version,
        epistemic_doubt_score=result.epistemic_doubt_score,
        interventions_input=[i.model_dump(mode="json") for i in payload.interventions],
        scenario_payload=result.model_dump(mode="json"),
    )

    elapsed_ms = round((time.perf_counter() - t0) * 1000, 2)
    return CounterfactualSimulateResponse(
        status="success",
        scenario=result,
        persisted=True,
        execution_time_ms=elapsed_ms,
    )


@router.get(
    "/scenarios",
    response_model=List[CounterfactualSimulationResult],
    summary="List persisted counterfactual scenarios for the authenticated user",
)
def list_counterfactual_scenarios(
    limit: int = 20,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> List[CounterfactualSimulationResult]:
    """List scenarios scoped strictly to the authenticated user."""
    records = CounterfactualScenarioRepository(db).list_by_user_id(current_user.id, limit=limit)
    return [CounterfactualSimulationResult.model_validate(r.scenario_payload) for r in records]


@router.get(
    "/scenarios/{scenario_id}",
    response_model=CounterfactualSimulationResult,
    summary="Retrieve a persisted counterfactual scenario by ID",
)
def get_counterfactual_scenario(
    scenario_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> CounterfactualSimulationResult:
    """Retrieve scenario with strict tenant ownership verification."""
    rec = CounterfactualScenarioRepository(db).get_by_id(scenario_id)
    if rec is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Counterfactual scenario '{scenario_id}' not found.",
        )
    if rec.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Forbidden: Cannot access another user's counterfactual scenario.",
        )
    return CounterfactualSimulationResult.model_validate(rec.scenario_payload)


@router.delete(
    "/scenarios/{scenario_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete a persisted counterfactual scenario owned by the authenticated user",
)
def delete_counterfactual_scenario(
    scenario_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    """Delete an owned counterfactual scenario."""
    repo = CounterfactualScenarioRepository(db)
    rec = repo.get_by_id(scenario_id)
    if rec is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Counterfactual scenario '{scenario_id}' not found.",
        )
    if rec.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Forbidden: Cannot delete another user's counterfactual scenario.",
        )
    repo.delete_by_id(scenario_id)

