"""End-to-end patient analysis orchestration service (POST /api/v1/analysis/run)."""

from __future__ import annotations

import json
import logging
from datetime import date, datetime, timezone
from typing import Any, Dict, List, Optional

from sqlalchemy.orm import Session

from app.agents.explainability_agent import compute_source_hash
from app.database.models import AnalysisSession, User
from app.database.repositories import (
    AgentOutputRepository,
    AnalysisSessionRepository,
    LabResultRepository,
    MedicalHistoryRepository,
    PatientProfileRepository,
    SymptomReportRepository,
)
from app.doctors.recommendations import recommend_doctors_for_consensus
from app.graph.state import create_initial_graph_state
from app.graph.workflow import run_clinical_graph
from app.ml.inference.predictor import RealtimePredictor
from app.schemas.analysis import (
    REASONING_GRAPH_SCHEMA_VERSION,
    AnalysisHistoryItem,
    AnalysisRunResponse,
)

logger = logging.getLogger("services.analysis_orchestrator")


def _compute_age_years(dob: Optional[date]) -> Optional[int]:
    if dob is None:
        return None
    today = date.today()
    return today.year - dob.year - ((today.month, today.day) < (dob.month, dob.day))


def _normalize_urgency(raw: Optional[str]) -> str:
    val = (raw or "routine").strip().lower()
    if val in {"routine", "low"}:
        return "routine"
    if val in {"moderate", "prompt"}:
        return "moderate"
    if val in {"urgent", "high"}:
        return "urgent"
    if val in {"emergency", "emergent", "immediate"}:
        return "emergency"
    return "routine"


def _serialize_session(
    row: AnalysisSession,
    patient_assessment: Optional[Dict[str, Any]] = None,
) -> AnalysisRunResponse:
    outputs = [
        {
            "agent_role": ao.agent_role,
            "findings": ao.findings,
            "confidence": ao.confidence,
            "reasoning_chain": ao.reasoning_chain or [],
            "evidence": ao.evidence or [],
            "challenges": ao.challenges or [],
        }
        for ao in (row.agent_outputs or [])
    ]
    return AnalysisRunResponse(
        session_id=row.id,
        status=row.status,
        urgency_level=row.urgency_level,
        consensus_score=row.consensus_score,
        has_minority_dissent=row.has_minority_dissent,
        patient_assessment=patient_assessment,
        consensus_verdict=row.consensus_verdict,
        debate_summary=row.debate_summary,
        reasoning_graph=row.reasoning_graph,
        disease_trajectory=row.disease_trajectory,
        counterfactuals=row.counterfactuals if isinstance(row.counterfactuals, list) else None,
        recommended_specialty=row.recommended_specialty,
        doctor_recommendations=row.doctor_recommendations or [],
        agent_outputs=outputs,
        created_at=row.created_at,
        completed_at=row.completed_at,
    )


def run_full_patient_analysis(
    user: User,
    db: Session,
    *,
    include_consensus: bool = True,
    provider: Optional[str] = None,
) -> AnalysisRunResponse:
    """Load stored patient DB records, run ML + LangGraph pipeline, and persist full session."""
    profile = PatientProfileRepository(db).get_by_user_id(user.id)
    history = MedicalHistoryRepository(db).get_latest_by_user_id(user.id)
    latest_symptoms = SymptomReportRepository(db).list_by_user_id(user.id, limit=1)
    latest_symptom = latest_symptoms[0] if latest_symptoms else None
    latest_lab = LabResultRepository(db).get_latest_by_user_id(user.id)

    # 1. Quantitative ML + Clinical Equations baseline
    patient_assessment: Optional[Dict[str, Any]] = None
    try:
        predictor = RealtimePredictor.get_instance()
        patient_assessment = predictor.predict_patient_assessment(user_id=user.id, db=db)
    except Exception as exc:
        logger.warning("RealtimePredictor baseline unavailable for user=%s: %s", user.id, exc)

    # 2. Create AnalysisSession row in running state
    session_repo = AnalysisSessionRepository(db)
    session_row = session_repo.create(
        user_id=user.id,
        symptom_report_id=latest_symptom.id if latest_symptom else None,
        status="running",
        current_phase="langgraph_orchestration",
        progress_percent=10,
    )

    demographics: Dict[str, Any] = {}
    if profile is not None:
        demographics = {
            "age": _compute_age_years(profile.date_of_birth),
            "gender": profile.gender,
            "height_cm": profile.height_cm,
            "weight_kg": profile.weight_kg,
            "waist_circumference_cm": profile.waist_circumference_cm,
            "smoking_status": profile.smoking_status,
            "activity_level": profile.activity_level,
            "blood_group": profile.blood_group,
            "sleep_hours": profile.sleep_hours,
            "daily_fruit_veg_intake": profile.daily_fruit_veg_intake,
            "stress_level": profile.stress_level,
        }

    symptoms_data: Dict[str, Any] = {}
    if latest_symptom is not None:
        symptoms_data = {
            "reported_text": latest_symptom.reported_text,
            "duration_days": latest_symptom.duration_days,
            "severity_self_rating": latest_symptom.severity_self_rating,
            "body_locations": latest_symptom.body_locations or [],
            "triggers": latest_symptom.triggers or [],
            "structured_symptoms": latest_symptom.structured_symptoms or [],
        }

    history_data: Dict[str, Any] = {}
    if history is not None:
        history_data = {
            "chronic_conditions": history.chronic_conditions or [],
            "past_surgeries": history.past_surgeries or [],
            "current_medications": history.current_medications or [],
            "allergies": history.allergies or [],
            "family_history": history.family_history or [],
            "notes": history.notes,
        }

    lab_data: Dict[str, Any] = dict(latest_lab.biomarkers) if latest_lab and latest_lab.biomarkers else {}
    ml_predictions: Dict[str, Any] = patient_assessment or {}

    initial_state = create_initial_graph_state(
        patient_demographics=demographics,
        symptoms_data=symptoms_data,
        medical_history_data=history_data,
        laboratory_data=lab_data,
        ml_predictions=ml_predictions,
        session_id=session_row.id,
        user_id=user.id,
        provider=provider,
    )

    # 3. Execute LangGraph multi-agent + consensus + explainability workflow
    try:
        final_state = run_clinical_graph(initial_state, include_consensus=include_consensus)
    except Exception as exc:
        session_repo.update_status(
            session_id=session_row.id,
            status="failed",
            current_phase="error",
            progress_percent=100,
            error_message=str(exc),
        )
        raise

    # 4. Persist AgentOutput child rows
    agent_repo = AgentOutputRepository(db)
    raw_outputs = final_state.get("agent_outputs") or []
    for out in raw_outputs:
        if not isinstance(out, dict):
            continue
        raw_findings = out.get("findings")
        findings_text = (
            raw_findings
            if isinstance(raw_findings, str)
            else json.dumps(raw_findings if raw_findings is not None else {})
        )
        agent_repo.create(
            analysis_session_id=session_row.id,
            agent_role=str(out.get("agent_role") or "specialist"),
            findings=findings_text,
            confidence=float(out.get("confidence") or 50.0),
            reasoning_chain=list(out.get("reasoning_chain") or []),
            evidence=list(out.get("evidence") or []),
            challenges=list(out.get("challenges") or []),
        )

    consensus = final_state.get("consensus_resolution")
    if not isinstance(consensus, dict):
        consensus = {}

    contradiction_res = final_state.get("contradiction_result")
    debate_tr = final_state.get("debate_transcript")
    recal_res = final_state.get("recalibration_result")
    reasoning_graph = final_state.get("reasoning_graph")
    disease_trajectory = final_state.get("disease_trajectory")
    counterfactuals = final_state.get("counterfactuals")

    debate_summary = {
        "contradiction_result": contradiction_res,
        "debate_transcript": debate_tr,
        "recalibration_result": recal_res,
    }

    consensus_score = consensus.get("consensus_confidence") or consensus.get("final_confidence")
    if consensus_score is not None:
        consensus_score = float(consensus_score)

    urgency = _normalize_urgency(
        consensus.get("urgency_level") or consensus.get("recommended_urgency")
    )
    has_dissent = bool(
        consensus.get("has_minority_dissent")
        or consensus.get("minority_opinions")
    )
    rounds_list = (debate_tr or {}).get("rounds") if isinstance(debate_tr, dict) else None
    rounds_count = len(rounds_list) if isinstance(rounds_list, list) and rounds_list else 1

    # 5. Match verified doctors deterministically (best-effort)
    doc_recs: List[Dict[str, Any]] = []
    rec_specialty: Optional[str] = None
    try:
        rec_result = recommend_doctors_for_consensus(
            db=db,
            consensus_verdict=consensus,
            session_urgency=urgency,
            limit=5,
        )
        if rec_result.mapping_result.matches:
            rec_specialty = rec_result.mapping_result.matches[0].specialty_display
        for ranked in rec_result.ranked_doctors:
            doc = ranked.doctor
            doc_recs.append(
                {
                    "id": doc.id,
                    "name": doc.name,
                    "specialty": doc.specialty,
                    "hospital_clinic": doc.hospital_clinic,
                    "area": doc.area,
                    "city": doc.city,
                    "distance_km": ranked.distance_km,
                    "experience_years": doc.experience_years,
                    "available_days": doc.available_days or [],
                    "is_available": doc.is_available,
                    "rating": doc.rating,
                }
            )
    except Exception as exc:
        logger.warning("Doctor recommendation step skipped for session=%s: %s", session_row.id, exc)

    now = datetime.now(timezone.utc)
    source_hash = compute_source_hash(
        agent_outputs=[o for o in raw_outputs if isinstance(o, dict)],
        contradiction_result=contradiction_res,
        debate_transcript=debate_tr,
        recalibration_result=recal_res,
        consensus_resolution=consensus,
    )

    updated = session_repo.update_results(
        session_row.id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        urgency_level=urgency,
        consensus_score=consensus_score,
        debate_rounds_count=rounds_count,
        has_minority_dissent=has_dissent,
        consensus_verdict=consensus,
        debate_summary=debate_summary,
        disease_trajectory=disease_trajectory if isinstance(disease_trajectory, dict) else None,
        counterfactuals=counterfactuals if isinstance(counterfactuals, list) else None,
        reasoning_graph=reasoning_graph if isinstance(reasoning_graph, dict) else None,
        reasoning_graph_version=REASONING_GRAPH_SCHEMA_VERSION,
        reasoning_graph_source_hash=source_hash,
        reasoning_graph_updated_at=now,
        recommended_specialty=rec_specialty,
        doctor_recommendations=doc_recs,
        completed_at=now,
    )
    db.refresh(updated or session_row)
    return _serialize_session(updated or session_row, patient_assessment=patient_assessment)


def get_latest_patient_analysis(user: User, db: Session) -> Optional[AnalysisRunResponse]:
    """Return the latest completed (or latest) AnalysisSession for the authenticated user."""
    sessions = AnalysisSessionRepository(db).list_by_user_id(user.id, limit=10)
    if not sessions:
        return None
    target = next((s for s in sessions if s.status == "completed"), sessions[0])
    return _serialize_session(target)


def list_patient_analysis_history(
    user: User, db: Session, limit: int = 20
) -> List[AnalysisHistoryItem]:
    """Return chronological summary list of AnalysisSessions for the authenticated user."""
    sessions = AnalysisSessionRepository(db).list_by_user_id(user.id, limit=limit)
    items: List[AnalysisHistoryItem] = []
    for s in sessions:
        verdict = s.consensus_verdict if isinstance(s.consensus_verdict, dict) else {}
        primary = (
            verdict.get("primary_condition")
            or verdict.get("primary_diagnosis")
            or verdict.get("primary_risk")
        )
        items.append(
            AnalysisHistoryItem(
                session_id=s.id,
                status=s.status,
                urgency_level=s.urgency_level,
                consensus_score=s.consensus_score,
                primary_condition=str(primary) if primary else None,
                recommended_specialty=s.recommended_specialty,
                created_at=s.created_at,
                completed_at=s.completed_at,
            )
        )
    return items
