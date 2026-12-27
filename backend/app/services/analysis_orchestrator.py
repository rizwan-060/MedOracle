"""End-to-end patient analysis orchestration service (POST /api/v1/analysis/run)."""

from __future__ import annotations

import json
import logging
import uuid
from datetime import date, datetime, timezone
from typing import Any, Dict, List, Optional

from fastapi import BackgroundTasks
from sqlalchemy.orm import Session

from app.agents.explainability_agent import compute_source_hash
from app.clinical.cardiovascular import calculate_framingham_10yr_cvd
from app.clinical.diabetes import calculate_findrisc_score
from app.clinical.kidney import calculate_ckd_epi_2021
from app.core.redis import RedisSessionAndDebateStore
from app.database.models import AgentOutput, AnalysisSession, User
from app.database.repositories import (
    AnalysisSessionRepository,
    DebateEventRepository,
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
    AnalysisCounterfactualResponse,
    AnalysisDebateResponse,
    AnalysisRunResponse,
    AnalysisStartResponse,
    AnalysisStatusResponse,
)
from app.tasks.analysis_tasks import dispatch_multi_agent_analysis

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


def _to_dict(obj: Any) -> Dict[str, Any]:
    if obj is None:
        return {}
    if isinstance(obj, dict):
        return obj
    if hasattr(obj, "model_dump"):
        return dict(obj.model_dump())
    return {}


def _sync_redis_state(
    store: Optional[RedisSessionAndDebateStore],
    session_id: str,
    user_id: str,
    *,
    status: str,
    current_phase: str,
    progress_percent: int,
    extra: Optional[Dict[str, Any]] = None,
) -> None:
    """Best-effort Redis session sync consistent with Step 15.1 ownership guards."""
    if store is None:
        return
    try:
        existing = store.get_session_state(session_id, user_id)
        if existing is None:
            store.set_session_state(
                session_id,
                user_id,
                {
                    "status": status,
                    "current_phase": current_phase,
                    "progress_percent": progress_percent,
                    **(extra or {}),
                },
            )
        else:
            store.update_session_progress(
                session_id,
                user_id,
                status=status,
                current_phase=current_phase,
                progress_percent=progress_percent,
                extra=extra,
            )
    except Exception as exc:
        logger.warning("Redis state sync failed for session=%s: %s", session_id, exc)


def _serialize_session(
    row: AnalysisSession,
    patient_assessment: Optional[Dict[str, Any]] = None,
    emergency_warning: Optional[str] = None,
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
    verdict = row.consensus_verdict if isinstance(row.consensus_verdict, dict) else None
    resolved_warning = emergency_warning or (
        verdict.get("emergency_warning") if verdict else None
    )
    return AnalysisRunResponse(
        session_id=row.id,
        status=row.status,
        urgency_level=row.urgency_level or "routine",
        consensus_score=row.consensus_score,
        has_minority_dissent=bool(row.has_minority_dissent),
        patient_assessment=patient_assessment,
        consensus_verdict=verdict,
        debate_summary=row.debate_summary,
        reasoning_graph=row.reasoning_graph,
        disease_trajectory=row.disease_trajectory,
        counterfactuals=row.counterfactuals if isinstance(row.counterfactuals, list) else None,
        recommended_specialty=row.recommended_specialty,
        doctor_recommendations=row.doctor_recommendations or [],
        emergency_warning=resolved_warning,
        error_message=row.error_message,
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
    redis_store: Optional[RedisSessionAndDebateStore] = None,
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

    # 2. Create AnalysisSession row in running state with claim token
    claim_token = uuid.uuid4().hex[:16]
    session_repo = AnalysisSessionRepository(db)
    session_row = session_repo.create(
        user_id=user.id,
        symptom_report_id=latest_symptom.id if latest_symptom else None,
        status="running",
        current_phase=f"running:{claim_token}",
        progress_percent=10,
    )

    store = redis_store if redis_store is not None else RedisSessionAndDebateStore()
    _sync_redis_state(
        store,
        session_row.id,
        user.id,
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
            "symptom_report": {
                "reported_text": latest_symptom.reported_text,
                "severity": latest_symptom.severity_self_rating,
                "duration_days": latest_symptom.duration_days,
                "body_locations": latest_symptom.body_locations or [],
                "triggers": latest_symptom.triggers or [],
            },
            "reported_text": latest_symptom.reported_text,
            "symptoms": latest_symptom.structured_symptoms or [],
            "structured_symptoms": latest_symptom.structured_symptoms or [],
            "duration_days": latest_symptom.duration_days,
            "severity": latest_symptom.severity_self_rating,
            "severity_self_rating": latest_symptom.severity_self_rating,
            "body_locations": latest_symptom.body_locations or [],
            "triggers": latest_symptom.triggers or [],
            "notes": latest_symptom.reported_text,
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

    lab_data: Dict[str, Any] = (
        dict(latest_lab.biomarkers) if latest_lab and latest_lab.biomarkers else {}
    )
    ml_predictions: Dict[str, Any] = dict(patient_assessment) if isinstance(patient_assessment, dict) else {}
    clinical_scores: Dict[str, Any] = {}

    def _extract_risk_pct(block: Any) -> Optional[float]:
        if not isinstance(block, dict):
            return None
        if block.get("risk_percentage") is not None:
            return round(float(block["risk_percentage"]), 2)
        if block.get("probability") is not None:
            return round(float(block["probability"]) * 100.0, 2)
        return None

    if isinstance(patient_assessment, dict):
        cardio = patient_assessment.get("cardiovascular")
        diab = patient_assessment.get("diabetes")
        diff = patient_assessment.get("differential_diagnosis")

        cardio_pct = _extract_risk_pct(cardio)
        if cardio_pct is not None:
            clinical_scores["cardiovascular_risk_percent"] = cardio_pct
            ml_predictions["cardiovascular_risk_percent"] = cardio_pct
            if isinstance(cardio, dict) and cardio.get("risk_tier"):
                ml_predictions["cardiovascular_risk_category"] = cardio["risk_tier"]

        diab_pct = _extract_risk_pct(diab)
        if diab_pct is not None:
            clinical_scores["diabetes_risk_percent"] = diab_pct
            ml_predictions["diabetes_risk_percent"] = diab_pct
            if isinstance(diab, dict) and diab.get("risk_tier"):
                ml_predictions["diabetes_risk_category"] = diab["risk_tier"]

        if isinstance(diff, dict) and isinstance(diff.get("top_candidates"), list):
            ml_predictions["top_differential_conditions"] = diff["top_candidates"]

    # Compute deterministic clinical scores from stored profile + labs when inputs exist
    age_years = demographics.get("age")
    raw_gender = str(demographics.get("gender") or "").strip().lower()
    clinical_gender = "female" if raw_gender == "female" else ("male" if raw_gender == "male" else None)

    if age_years is not None and clinical_gender is not None:
        chronics = [str(c).lower() for c in history_data.get("chronic_conditions", [])]
        meds_text = " ".join(str(m).lower() for m in history_data.get("current_medications", []))
        has_htn = any("hypertension" in c or "high blood pressure" in c for c in chronics)
        has_diab = any("diabetes" in c for c in chronics)
        on_bp_meds = has_htn or any(
            k in meds_text for k in ("amlodipine", "lisinopril", "losartan", "valsartan", "atenolol", "metoprolol")
        )
        is_smoker = demographics.get("smoking_status") == "current_smoker"

        sbp = lab_data.get("systolic_bp")
        tc = lab_data.get("total_cholesterol_mg_dl")
        hdl = lab_data.get("hdl_cholesterol_mg_dl")
        if 20 <= age_years <= 100 and sbp and tc and hdl:
            try:
                fram = calculate_framingham_10yr_cvd(
                    age=int(age_years),
                    gender=clinical_gender,  # type: ignore[arg-type]
                    total_cholesterol_mg_dl=float(tc),
                    hdl_cholesterol_mg_dl=float(hdl),
                    systolic_bp=float(sbp),
                    is_treated_for_hypertension=on_bp_meds,
                    is_smoker=is_smoker,
                    has_diabetes=has_diab,
                )
                clinical_scores["framingham_risk_percent"] = fram["risk_score_percent"]
                clinical_scores["framingham_risk_category"] = fram["risk_category"]
            except Exception as exc:
                logger.warning("Framingham computation skipped: %s", exc)

        if 18 <= age_years <= 110:
            try:
                fam_text = " ".join(str(f).lower() for f in history_data.get("family_history", []))
                if any(r in fam_text for r in ("father", "mother", "parent", "sibling", "brother", "sister")) and "diabetes" in fam_text:
                    fam_diab = "first_degree"
                elif "diabetes" in fam_text:
                    fam_diab = "second_degree"
                else:
                    fam_diab = "none"

                act = str(demographics.get("activity_level") or "").lower()
                daily_act = act in ("moderate", "high")
                daily_veg = bool(demographics.get("daily_fruit_veg_intake")) if demographics.get("daily_fruit_veg_intake") is not None else False
                fbg = lab_data.get("fasting_blood_glucose_mg_dl")
                hba1c = lab_data.get("hba1c_percent")
                high_glu = has_diab or (fbg is not None and float(fbg) >= 100.0) or (hba1c is not None and float(hba1c) >= 5.7)

                find = calculate_findrisc_score(
                    age=int(age_years),
                    gender=clinical_gender,  # type: ignore[arg-type]
                    height_cm=demographics.get("height_cm"),
                    weight_kg=demographics.get("weight_kg"),
                    waist_circumference_cm=demographics.get("waist_circumference_cm"),
                    physical_activity_30min_daily=daily_act,
                    daily_fruit_veg_intake=daily_veg,
                    takes_hypertension_meds=on_bp_meds,
                    history_high_blood_glucose=high_glu,
                    family_history_diabetes=fam_diab,  # type: ignore[arg-type]
                )
                clinical_scores["findrisc_score"] = find["total_score"]
                clinical_scores["findrisc_risk_category"] = find["risk_category"]
                clinical_scores["findrisc_risk_percent"] = find["ten_year_risk_percent_approx"]
            except Exception as exc:
                logger.warning("FINDRISC computation skipped: %s", exc)

        creatinine = lab_data.get("serum_creatinine_mg_dl")
        if 18 <= age_years <= 120 and creatinine:
            try:
                ckd = calculate_ckd_epi_2021(
                    serum_creatinine_mg_dl=float(creatinine),
                    age=int(age_years),
                    gender=clinical_gender,  # type: ignore[arg-type]
                )
                clinical_scores["ckd_epi_egfr"] = ckd["egfr_ml_min_1_73m2"]
                clinical_scores["ckd_stage"] = ckd["kdigo_stage"]
            except Exception as exc:
                logger.warning("CKD-EPI computation skipped: %s", exc)

    initial_state = create_initial_graph_state(
        patient_demographics=demographics,
        symptoms_data=symptoms_data,
        medical_history_data=history_data,
        laboratory_data=lab_data,
        clinical_scores=clinical_scores,
        ml_predictions=ml_predictions,
        session_id=session_row.id,
        user_id=user.id,
        provider=provider,
    )

    # 3. Execute LangGraph multi-agent + consensus + explainability workflow
    try:
        final_state = run_clinical_graph(initial_state, include_consensus=include_consensus)
    except Exception as exc:
        db.rollback()
        session_repo.update_status(
            session_id=session_row.id,
            status="failed",
            current_phase="error",
            progress_percent=100,
            error_message=str(exc),
        )
        _sync_redis_state(
            store,
            session_row.id,
            user.id,
            status="failed",
            current_phase="error",
            progress_percent=100,
            extra={"error_message": str(exc)},
        )
        raise

    consensus = _to_dict(final_state.get("consensus_resolution"))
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

    raw_score = consensus.get("consensus_confidence")
    if raw_score is None:
        raw_score = consensus.get("final_confidence")
    if raw_score is None and isinstance(consensus.get("claim_resolutions"), list):
        claim_confs = [
            float(c["final_confidence"])
            for c in consensus["claim_resolutions"]
            if isinstance(c, dict) and c.get("final_confidence") is not None
        ]
        if claim_confs:
            raw_score = round(sum(claim_confs) / len(claim_confs), 2)
    consensus_score = float(raw_score) if raw_score is not None else None

    # Urgency: check explicit fields first, then escalate from safety warnings / critical diagnoses.
    explicit_urgency = consensus.get("urgency_level") or consensus.get("recommended_urgency")
    urgency = _normalize_urgency(explicit_urgency)
    severity_rank = {"routine": 0, "moderate": 1, "urgent": 2, "emergency": 3}
    for warn in consensus.get("clinical_safety_warnings") or []:
        if isinstance(warn, dict):
            mapped = _normalize_urgency(warn.get("level"))
            if severity_rank.get(mapped, 0) > severity_rank.get(urgency, 0):
                urgency = mapped
    if consensus.get("safety_critical_diagnoses"):
        if severity_rank.get("urgent", 2) > severity_rank.get(urgency, 0):
            urgency = "urgent"

    claim_resolutions = consensus.get("claim_resolutions") or []
    claim_dissent = any(
        isinstance(c, dict) and bool(c.get("minority_dissent") or c.get("dissenting_agents"))
        for c in claim_resolutions
    )
    has_dissent = bool(
        consensus.get("has_minority_dissent")
        or consensus.get("minority_opinions")
        or claim_dissent
        or consensus.get("overall_outcome") in ("PARTIAL_CONSENSUS", "UNRESOLVED_CONSENSUS")
    )

    audit_tr = consensus.get("audit_transcript") if isinstance(consensus.get("audit_transcript"), dict) else {}
    rounds_list = (debate_tr or {}).get("rounds") if isinstance(debate_tr, dict) else None
    if audit_tr.get("total_rounds") is not None:
        rounds_count = int(audit_tr["total_rounds"])
    elif isinstance(debate_tr, dict) and debate_tr.get("total_rounds") is not None:
        rounds_count = int(debate_tr["total_rounds"])
    elif isinstance(rounds_list, list):
        rounds_count = len(rounds_list)
    else:
        rounds_count = 1

    # 4. Match verified doctors deterministically (best-effort)
    doc_recs: List[Dict[str, Any]] = []
    rec_specialty: Optional[str] = None
    emergency_warning: Optional[str] = None
    try:
        rec_result = recommend_doctors_for_consensus(
            db=db,
            consensus_verdict=consensus,
            session_urgency=urgency,
            limit=5,
        )
        if rec_result.is_emergency and rec_result.emergency_warning:
            emergency_warning = rec_result.emergency_warning
        if rec_result.mapping_result.matches:
            rec_specialty = rec_result.mapping_result.matches[0].specialty_label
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
    raw_outputs = final_state.get("agent_outputs") or []
    source_hash = compute_source_hash(
        agent_outputs=[o for o in raw_outputs if isinstance(o, dict)],
        contradiction_result=contradiction_res,
        debate_transcript=debate_tr,
        recalibration_result=recal_res,
        consensus_resolution=consensus,
    )

    # 5. Atomic transaction persisting AgentOutputs + completed AnalysisSession
    try:
        for out in raw_outputs:
            if not isinstance(out, dict):
                continue
            raw_findings = out.get("findings")
            findings_text = (
                raw_findings
                if isinstance(raw_findings, str)
                else json.dumps(raw_findings if raw_findings is not None else {})
            )
            db.add(
                AgentOutput(
                    analysis_session_id=session_row.id,
                    agent_role=str(out.get("agent_role") or "specialist"),
                    findings=findings_text,
                    confidence=float(
                        out.get("confidence") if out.get("confidence") is not None else 50.0
                    ),
                    reasoning_chain=list(out.get("reasoning_chain") or []),
                    evidence=list(out.get("evidence") or []),
                    challenges=list(out.get("challenges") or []),
                )
            )

        session_row.status = "completed"
        session_row.current_phase = "completed"
        session_row.progress_percent = 100
        session_row.urgency_level = urgency
        session_row.consensus_score = consensus_score
        session_row.debate_rounds_count = rounds_count
        session_row.has_minority_dissent = has_dissent
        session_row.consensus_verdict = consensus
        session_row.debate_summary = debate_summary
        session_row.disease_trajectory = (
            disease_trajectory if isinstance(disease_trajectory, dict) else None
        )
        session_row.counterfactuals = (
            counterfactuals if isinstance(counterfactuals, list) else None
        )
        session_row.reasoning_graph = (
            reasoning_graph if isinstance(reasoning_graph, dict) else None
        )
        session_row.reasoning_graph_version = REASONING_GRAPH_SCHEMA_VERSION
        session_row.reasoning_graph_source_hash = source_hash
        session_row.reasoning_graph_updated_at = now
        session_row.recommended_specialty = rec_specialty
        session_row.doctor_recommendations = doc_recs
        session_row.completed_at = now

        db.commit()
        db.refresh(session_row)
    except Exception as exc:
        db.rollback()
        session_repo.update_status(
            session_id=session_row.id,
            status="failed",
            current_phase="persistence_error",
            progress_percent=100,
            error_message=f"Database persistence failed: {exc}",
        )
        _sync_redis_state(
            store,
            session_row.id,
            user.id,
            status="failed",
            current_phase="persistence_error",
            progress_percent=100,
            extra={"error_message": str(exc)},
        )
        raise

    _sync_redis_state(
        store,
        session_row.id,
        user.id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        extra={"consensus_reached": bool(consensus)},
    )

    return _serialize_session(
        session_row,
        patient_assessment=patient_assessment,
        emergency_warning=emergency_warning,
    )


def get_latest_patient_analysis(user: User, db: Session) -> Optional[AnalysisRunResponse]:
    """Return the chronologically latest AnalysisSession for the authenticated user."""
    sessions = AnalysisSessionRepository(db).list_by_user_id(user.id, limit=1)
    if not sessions:
        return None
    return _serialize_session(sessions[0])


def list_patient_analysis_history(
    user: User, db: Session, limit: int = 20
) -> List[AnalysisHistoryItem]:
    """Return chronological summary list of AnalysisSessions for the authenticated user."""
    sessions = AnalysisSessionRepository(db).list_by_user_id(user.id, limit=limit)
    items: List[AnalysisHistoryItem] = []
    for s in sessions:
        verdict = s.consensus_verdict if isinstance(s.consensus_verdict, dict) else {}
        primary_list = verdict.get("primary_diagnoses")
        diff_list = verdict.get("differential_diagnoses")
        primary = (
            verdict.get("primary_condition")
            or verdict.get("primary_diagnosis")
            or verdict.get("primary_risk")
            or (primary_list[0] if isinstance(primary_list, list) and primary_list else None)
            or (diff_list[0] if isinstance(diff_list, list) and diff_list else None)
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


def _sanitize_phase(phase: Optional[str]) -> str:
    if not phase:
        return "queued"
    if phase.startswith("running:"):
        return "langgraph_orchestration"
    if phase.startswith("retrying:"):
        return "retrying"
    return phase


def start_async_patient_analysis(
    user: User,
    db: Session,
    *,
    symptom_report_id: Optional[str] = None,
    include_latest_labs: bool = True,
    include_medical_history: bool = True,
    include_consensus: bool = True,
    provider: Optional[str] = None,
    background_tasks: Optional[BackgroundTasks] = None,
    redis_store: Optional[RedisSessionAndDebateStore] = None,
) -> AnalysisStartResponse:
    """Create a pending AnalysisSession and dispatch execution via Step 15.2 dispatcher."""
    profile = PatientProfileRepository(db).get_by_user_id(user.id)

    symptom_repo = SymptomReportRepository(db)
    if symptom_report_id is not None:
        latest_symptom = symptom_repo.get_by_id(symptom_report_id, user_id=user.id)
        if latest_symptom is None:
            raise PermissionError("Symptom report not found or access denied.")
    else:
        latest_list = symptom_repo.list_by_user_id(user.id, limit=1)
        latest_symptom = latest_list[0] if latest_list else None

    history = (
        MedicalHistoryRepository(db).get_latest_by_user_id(user.id)
        if include_medical_history
        else None
    )
    latest_lab = (
        LabResultRepository(db).get_latest_by_user_id(user.id)
        if include_latest_labs
        else None
    )

    patient_assessment: Optional[Dict[str, Any]] = None
    try:
        predictor = RealtimePredictor.get_instance()
        patient_assessment = predictor.predict_patient_assessment(user_id=user.id, db=db)
    except Exception as exc:
        logger.warning("RealtimePredictor baseline unavailable for user=%s: %s", user.id, exc)

    session_row = AnalysisSessionRepository(db).create(
        user_id=user.id,
        symptom_report_id=latest_symptom.id if latest_symptom else None,
        status="pending",
        current_phase="queued",
        progress_percent=0,
    )

    store = redis_store if redis_store is not None else RedisSessionAndDebateStore()
    _sync_redis_state(
        store,
        session_row.id,
        user.id,
        status="queued",
        current_phase="queued",
        progress_percent=0,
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
            "symptom_report": {
                "reported_text": latest_symptom.reported_text,
                "severity": latest_symptom.severity_self_rating,
                "duration_days": latest_symptom.duration_days,
                "body_locations": latest_symptom.body_locations or [],
                "triggers": latest_symptom.triggers or [],
            },
            "reported_text": latest_symptom.reported_text,
            "symptoms": latest_symptom.structured_symptoms or [],
            "structured_symptoms": latest_symptom.structured_symptoms or [],
            "duration_days": latest_symptom.duration_days,
            "severity": latest_symptom.severity_self_rating,
            "severity_self_rating": latest_symptom.severity_self_rating,
            "body_locations": latest_symptom.body_locations or [],
            "triggers": latest_symptom.triggers or [],
            "notes": latest_symptom.reported_text,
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

    lab_data: Dict[str, Any] = (
        dict(latest_lab.biomarkers) if latest_lab and latest_lab.biomarkers else {}
    )
    ml_predictions: Dict[str, Any] = patient_assessment or {}
    clinical_scores: Dict[str, Any] = {}
    if isinstance(patient_assessment, dict):
        cardio = patient_assessment.get("cardiovascular")
        diab = patient_assessment.get("diabetes")
        if isinstance(cardio, dict) and cardio.get("probability") is not None:
            clinical_scores["cardiovascular_risk_percent"] = round(
                float(cardio["probability"]) * 100.0, 2
            )
        if isinstance(diab, dict) and diab.get("probability") is not None:
            clinical_scores["diabetes_risk_percent"] = round(
                float(diab["probability"]) * 100.0, 2
            )

    initial_state = create_initial_graph_state(
        patient_demographics=demographics,
        symptoms_data=symptoms_data,
        medical_history_data=history_data,
        laboratory_data=lab_data,
        clinical_scores=clinical_scores,
        ml_predictions=ml_predictions,
        session_id=session_row.id,
        user_id=user.id,
        provider=provider,
    )

    dispatch_res = dispatch_multi_agent_analysis(
        session_id=session_row.id,
        user_id=user.id,
        state_payload=dict(initial_state),
        include_consensus=include_consensus,
        background_tasks=background_tasks,
        store=store,
    )

    return AnalysisStartResponse(
        session_id=session_row.id,
        status=str(dispatch_res.get("status") or "queued"),
        dispatch_mode=str(dispatch_res.get("dispatch_mode") or "fastapi_background_tasks"),
        distributed_worker=bool(dispatch_res.get("distributed_worker", False)),
        task_id=dispatch_res.get("task_id"),
        created_at=session_row.created_at,
        estimated_duration_seconds=12,
    )


def get_patient_analysis_status(
    session_id: str,
    user: User,
    db: Session,
    *,
    redis_store: Optional[RedisSessionAndDebateStore] = None,
) -> AnalysisStatusResponse:
    """Return authoritative session status with tenant ownership enforcement."""
    row = AnalysisSessionRepository(db).get_by_id(session_id)
    if row is None or row.user_id != user.id:
        raise PermissionError("Access denied or analysis session unavailable.")

    status_val = row.status
    phase_val = _sanitize_phase(row.current_phase)
    progress_val = max(0, min(100, int(row.progress_percent or 0)))
    error_val = row.error_message

    # Only overlay Redis progress when DB is non-terminal.
    if status_val not in ("completed", "failed"):
        store = redis_store if redis_store is not None else RedisSessionAndDebateStore()
        try:
            cached = store.get_session_state(session_id, user.id)
            if isinstance(cached, dict):
                cached_progress = cached.get("progress_percent")
                if (
                    isinstance(cached_progress, int)
                    and not isinstance(cached_progress, bool)
                    and cached_progress >= progress_val
                ):
                    is_fresher = cached_progress > progress_val or (
                        status_val == "pending" and cached.get("status") == "queued"
                    )
                    progress_val = max(0, min(100, cached_progress))
                    if is_fresher:
                        if cached.get("status") in ("queued", "running", "retrying", "debating"):
                            status_val = str(cached["status"])
                        if isinstance(cached.get("current_phase"), str):
                            phase_val = _sanitize_phase(cached["current_phase"])
        except Exception as exc:
            logger.debug("Redis status overlay unavailable for session=%s: %s", session_id, exc)

    return AnalysisStatusResponse(
        session_id=row.id,
        status=status_val,
        current_phase=phase_val,
        progress_percent=progress_val,
        error=error_val,
        updated_at=row.updated_at,
    )


def _get_owned_session(session_id: str, user: User, db: Session) -> AnalysisSession:
    row = AnalysisSessionRepository(db).get_by_id(session_id)
    if row is None or row.user_id != user.id:
        raise PermissionError("Access denied or analysis session unavailable.")
    return row


def get_patient_analysis_result(
    session_id: str,
    user: User,
    db: Session,
) -> AnalysisRunResponse:
    """Return full persisted analysis result for an owned AnalysisSession (Step 17.2)."""
    row = _get_owned_session(session_id, user, db)
    return _serialize_session(row)


def get_patient_analysis_debate(
    session_id: str,
    user: User,
    db: Session,
    *,
    redis_store: Optional[RedisSessionAndDebateStore] = None,
) -> AnalysisDebateResponse:
    """Return debate transcript, contradictions, recalibration, and events for an owned session."""
    row = _get_owned_session(session_id, user, db)
    ds = row.debate_summary if isinstance(row.debate_summary, dict) else {}

    event_rows = DebateEventRepository(db).list_events_after(
        session_id=row.id, after_sequence=0, limit=500
    )
    events: List[Dict[str, Any]] = [
        {
            "id": ev.id,
            "sequence_number": ev.sequence_number,
            "event_type": ev.event_type,
            "agent_role": ev.agent_role,
            "payload": ev.payload or {},
            "created_at": ev.created_at.isoformat() if ev.created_at else None,
        }
        for ev in event_rows
    ]

    # Redis fallback is only appropriate for non-terminal sessions; terminal DB state is authoritative.
    if not events and row.status not in ("completed", "failed"):
        store = redis_store if redis_store is not None else RedisSessionAndDebateStore()
        try:
            cached_history = store.get_debate_history(row.id, user.id)
            if isinstance(cached_history, dict):
                raw_events = cached_history.get("events")
                if isinstance(raw_events, list):
                    events = [ev for ev in raw_events if isinstance(ev, dict)]
            elif isinstance(cached_history, list):
                events = [ev for ev in cached_history if isinstance(ev, dict)]
        except Exception as exc:
            logger.debug("Redis debate history unavailable for session=%s: %s", row.id, exc)

    transcript = ds.get("debate_transcript")
    if transcript is None and ds:
        transcript = ds

    return AnalysisDebateResponse(
        session_id=row.id,
        status=row.status,
        debate_rounds_count=int(row.debate_rounds_count or 0),
        has_minority_dissent=bool(row.has_minority_dissent),
        transcript=transcript,
        contradiction_result=ds.get("contradiction_result"),
        recalibration_result=ds.get("recalibration_result"),
        events=events,
    )


def get_patient_analysis_counterfactual(
    session_id: str,
    user: User,
    db: Session,
) -> AnalysisCounterfactualResponse:
    """Return persisted counterfactual lifestyle simulations for an owned session (Step 17.2)."""
    row = _get_owned_session(session_id, user, db)
    scenarios = row.counterfactuals if isinstance(row.counterfactuals, list) else []
    trajectory = row.disease_trajectory if isinstance(row.disease_trajectory, dict) else None

    return AnalysisCounterfactualResponse(
        session_id=row.id,
        status=row.status,
        counterfactuals=scenarios,
        scenario_count=len(scenarios),
        disease_trajectory=trajectory,
    )
