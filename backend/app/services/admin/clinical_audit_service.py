"""Pseudonymous debate, clinical safety audit, and forecasting oversight services (Step 16.4)."""

from __future__ import annotations

import hashlib
from collections import defaultdict
from typing import Any, Dict, List, Optional, Tuple

from sqlalchemy.orm import Session

from app.database.models import (
    AnalysisSession,
    CounterfactualScenarioRecord,
    DiseaseTrajectoryForecast,
)
from app.database.repositories import AdminClinicalAuditRepository
from app.schemas.admin import (
    AdminAgentOutputItem,
    AdminDebateEventItem,
    CounterfactualsSummaryResponse,
    FlaggedSessionItem,
    FlaggedSessionListResponse,
    SessionAuditDetailResponse,
    TrajectoryCalibrationResponse,
    TrajectoryDomainCalibrationItem,
)

_PII_STRIP_KEYS = frozenset(
    {
        "email",
        "full_name",
        "patient_name",
        "phone",
        "contact_phone",
        "address",
        "ssn",
        "password",
        "hashed_password",
    }
)
_IDENTITY_MASK_KEYS = frozenset({"user_id", "patient_id"})


def mask_patient_id(user_id: str) -> str:
    """Return a deterministic one-way pseudonymous patient reference."""
    digest = hashlib.sha256(str(user_id).encode("utf-8")).hexdigest()[:12]
    return f"pt_{digest}"


def _scrub_clinical_payload(value: Any, *, patient_ref: str) -> Any:
    """Recursively remove patient PII and mask embedded user_id/patient_id fields."""
    if isinstance(value, dict):
        cleaned: Dict[str, Any] = {}
        for key, item in value.items():
            lowered = str(key).lower()
            if lowered in _PII_STRIP_KEYS:
                continue
            if lowered in _IDENTITY_MASK_KEYS:
                cleaned[key] = patient_ref if item is not None else None
                continue
            cleaned[key] = _scrub_clinical_payload(item, patient_ref=patient_ref)
        return cleaned
    if isinstance(value, list):
        return [_scrub_clinical_payload(item, patient_ref=patient_ref) for item in value]
    return value


def _extract_doubt_and_warnings(session: AnalysisSession) -> Tuple[Optional[float], int, List[str]]:
    """Inspect session columns and JSON verdict/debate fields for safety & divergence flags."""
    verdict = session.consensus_verdict if isinstance(session.consensus_verdict, dict) else {}
    debate = session.debate_summary if isinstance(session.debate_summary, dict) else {}

    doubt_candidates = [
        verdict.get("global_epistemic_doubt_score"),
        verdict.get("epistemic_doubt_score"),
        debate.get("epistemic_doubt_score"),
        debate.get("global_epistemic_doubt_score"),
    ]
    epistemic_doubt: Optional[float] = None
    for candidate in doubt_candidates:
        if isinstance(candidate, (int, float)):
            epistemic_doubt = float(candidate)
            break

    warnings_raw = verdict.get("clinical_safety_warnings")
    if not isinstance(warnings_raw, list):
        transcript = verdict.get("audit_transcript")
        if isinstance(transcript, dict) and isinstance(transcript.get("clinical_safety_warnings"), list):
            warnings_raw = transcript.get("clinical_safety_warnings")
        else:
            warnings_raw = []

    safety_critical = verdict.get("safety_critical_diagnoses")
    safety_critical_list = safety_critical if isinstance(safety_critical, list) else []
    warnings_count = len(warnings_raw) + len(safety_critical_list)

    reasons: List[str] = []
    if bool(session.has_minority_dissent):
        reasons.append("minority_dissent")
    if session.status == "failed":
        reasons.append("failed_session")

    unresolved_issues = verdict.get("unresolved_issues")
    unresolved_disagreements = debate.get("unresolved_disagreements")
    if (
        verdict.get("overall_outcome") == "unresolved_divergence"
        or debate.get("convergence_status") == "unresolved_divergence"
        or (isinstance(unresolved_issues, list) and len(unresolved_issues) > 0)
        or (isinstance(unresolved_disagreements, list) and len(unresolved_disagreements) > 0)
    ):
        reasons.append("unresolved_divergence")

    if epistemic_doubt is not None and epistemic_doubt >= 0.5:
        reasons.append("high_epistemic_doubt")

    if warnings_count > 0 or session.urgency_level in ("urgent", "emergency"):
        reasons.append("safety_warning")

    return epistemic_doubt, warnings_count, reasons


def list_flagged_sessions(
    db: Session,
    *,
    reason: Optional[str] = None,
    min_doubt: float = 0.5,
    urgency_level: Optional[str] = None,
    status: Optional[str] = None,
    limit: int = 50,
    offset: int = 0,
) -> FlaggedSessionListResponse:
    """Return pseudonymous queue of flagged sessions (dissent, divergence, high doubt, safety warnings)."""
    repo = AdminClinicalAuditRepository(db)
    sessions = repo.list_sessions_for_flag_review(
        status=status,
        urgency_level=urgency_level,
    )

    matched: List[FlaggedSessionItem] = []
    reason_filter = reason.strip() if reason and reason.strip() else None

    for session in sessions:
        epistemic_doubt, warnings_count, reasons = _extract_doubt_and_warnings(session)
        # Re-evaluate high_epistemic_doubt against caller's min_doubt threshold
        reasons = [r for r in reasons if r != "high_epistemic_doubt"]
        if epistemic_doubt is not None and epistemic_doubt >= min_doubt:
            reasons.append("high_epistemic_doubt")

        if not reasons:
            continue
        if reason_filter and reason_filter not in reasons:
            continue

        matched.append(
            FlaggedSessionItem(
                session_id=session.id,
                patient_ref=mask_patient_id(session.user_id),
                status=session.status,
                current_phase=session.current_phase,
                urgency_level=session.urgency_level,
                consensus_score=session.consensus_score,
                has_minority_dissent=bool(session.has_minority_dissent),
                epistemic_doubt_score=epistemic_doubt,
                safety_warnings_count=warnings_count,
                flag_reasons=reasons,
                created_at=session.created_at,
                updated_at=session.updated_at,
            )
        )

    total = len(matched)
    page = matched[offset : offset + limit]
    return FlaggedSessionListResponse(
        items=page,
        total=total,
        limit=limit,
        offset=offset,
        has_more=(offset + len(page)) < total,
    )


def get_session_audit(db: Session, *, session_id: str) -> SessionAuditDetailResponse:
    """Return read-only pseudonymous audit trail for an analysis session."""
    repo = AdminClinicalAuditRepository(db)
    bundle = repo.get_session_audit_bundle(session_id)
    if bundle is None:
        raise LookupError(f"AnalysisSession '{session_id}' not found.")

    session, agent_outputs, debate_events = bundle
    patient_ref = mask_patient_id(session.user_id)

    sanitized_outputs = [
        AdminAgentOutputItem(
            id=ao.id,
            agent_role=ao.agent_role,
            round_number=ao.round_number,
            target_agent_role=ao.target_agent_role,
            findings=ao.findings,
            confidence=ao.confidence,
            confidence_delta=ao.confidence_delta,
            reasoning_chain=_scrub_clinical_payload(ao.reasoning_chain or [], patient_ref=patient_ref),
            evidence=_scrub_clinical_payload(ao.evidence or [], patient_ref=patient_ref),
            challenges=_scrub_clinical_payload(ao.challenges or [], patient_ref=patient_ref),
            metadata_payload=_scrub_clinical_payload(ao.metadata_payload or {}, patient_ref=patient_ref),
            created_at=ao.created_at,
        )
        for ao in agent_outputs
    ]

    sanitized_events = [
        AdminDebateEventItem(
            id=ev.id,
            sequence_number=ev.sequence_number,
            event_type=ev.event_type,
            agent_role=ev.agent_role,
            target_agent_role=ev.target_agent_role,
            round_number=ev.round_number,
            claim_id=ev.claim_id,
            status=ev.status,
            evidence_references=list(ev.evidence_references or []),
            payload=_scrub_clinical_payload(ev.payload or {}, patient_ref=patient_ref),
            created_at=ev.created_at,
        )
        for ev in debate_events
    ]

    return SessionAuditDetailResponse(
        session_id=session.id,
        patient_ref=patient_ref,
        status=session.status,
        current_phase=session.current_phase,
        urgency_level=session.urgency_level,
        consensus_score=session.consensus_score,
        debate_rounds_count=session.debate_rounds_count,
        has_minority_dissent=bool(session.has_minority_dissent),
        recommended_specialty=session.recommended_specialty,
        error_message=session.error_message,
        agent_outputs=sanitized_outputs,
        debate_events=sanitized_events,
        reasoning_graph=_scrub_clinical_payload(session.reasoning_graph, patient_ref=patient_ref),
        consensus_verdict=_scrub_clinical_payload(session.consensus_verdict, patient_ref=patient_ref),
        debate_summary=_scrub_clinical_payload(session.debate_summary, patient_ref=patient_ref),
        created_at=session.created_at,
        completed_at=session.completed_at,
    )


def _extract_predicted_risk(forecast: DiseaseTrajectoryForecast) -> Optional[float]:
    if forecast.current_risk_percent is not None:
        return float(forecast.current_risk_percent)
    payload = forecast.forecast_payload if isinstance(forecast.forecast_payload, dict) else {}
    horizons = payload.get("horizons")
    if isinstance(horizons, list):
        for h in horizons:
            if isinstance(h, dict) and isinstance(h.get("projected_risk_percent"), (int, float)):
                return float(h["projected_risk_percent"])
    return None


def _compute_calibration_bucket(
    key: str, forecasts: List[DiseaseTrajectoryForecast]
) -> TrajectoryDomainCalibrationItem:
    obs_count = 0
    paired_preds: List[float] = []
    paired_obs: List[float] = []
    outcome_labels: List[int] = []

    for fc in forecasts:
        pred_val = _extract_predicted_risk(fc)
        for obs in fc.observations:
            obs_count += 1
            if obs.actual_outcome_label is not None:
                outcome_labels.append(int(obs.actual_outcome_label))
            if pred_val is not None and obs.observed_risk_percent is not None:
                paired_preds.append(pred_val)
                paired_obs.append(float(obs.observed_risk_percent))

    mean_pred = round(sum(paired_preds) / len(paired_preds), 3) if paired_preds else None
    mean_obs = round(sum(paired_obs) / len(paired_obs), 3) if paired_obs else None
    mae = (
        round(sum(abs(p - o) for p, o in zip(paired_preds, paired_obs)) / len(paired_preds), 3)
        if paired_preds
        else None
    )
    bias = (
        round(sum(p - o for p, o in zip(paired_preds, paired_obs)) / len(paired_preds), 3)
        if paired_preds
        else None
    )
    pos_rate = (
        round(sum(1 for x in outcome_labels if x == 1) / len(outcome_labels), 4)
        if outcome_labels
        else None
    )

    return TrajectoryDomainCalibrationItem(
        key=key,
        forecast_count=len(forecasts),
        observation_count=obs_count,
        mean_predicted_risk_percent=mean_pred,
        mean_observed_risk_percent=mean_obs,
        mean_absolute_error_percent=mae,
        signed_bias_percent=bias,
        positive_outcome_rate=pos_rate,
    )


def get_trajectory_calibration(db: Session) -> TrajectoryCalibrationResponse:
    """Aggregate read-only calibration drift summary without exposing patient identities."""
    repo = AdminClinicalAuditRepository(db)
    forecasts = repo.list_forecasts_with_observations()

    by_domain_map: Dict[str, List[DiseaseTrajectoryForecast]] = defaultdict(list)
    by_version_map: Dict[str, List[DiseaseTrajectoryForecast]] = defaultdict(list)

    forecasts_with_obs = 0
    total_obs = 0
    paired_preds: List[float] = []
    paired_obs: List[float] = []
    outcome_labels: List[int] = []
    doubt_scores: List[float] = []

    for fc in forecasts:
        by_domain_map[fc.disease_domain].append(fc)
        by_version_map[fc.model_version].append(fc)
        doubt_scores.append(float(fc.epistemic_doubt_score or 0.0))

        obs_list = list(fc.observations or [])
        if obs_list:
            forecasts_with_obs += 1
        pred_val = _extract_predicted_risk(fc)
        for obs in obs_list:
            total_obs += 1
            if obs.actual_outcome_label is not None:
                outcome_labels.append(int(obs.actual_outcome_label))
            if pred_val is not None and obs.observed_risk_percent is not None:
                paired_preds.append(pred_val)
                paired_obs.append(float(obs.observed_risk_percent))

    overall = _compute_calibration_bucket("overall", forecasts)
    domain_items = [
        _compute_calibration_bucket(domain, items)
        for domain, items in sorted(by_domain_map.items())
    ]
    version_items = [
        _compute_calibration_bucket(ver, items)
        for ver, items in sorted(by_version_map.items())
    ]

    mean_doubt = round(sum(doubt_scores) / len(doubt_scores), 4) if doubt_scores else None

    return TrajectoryCalibrationResponse(
        total_forecasts=len(forecasts),
        forecasts_with_observations=forecasts_with_obs,
        total_observations=total_obs,
        paired_risk_observations=len(paired_preds),
        mean_predicted_risk_percent=overall.mean_predicted_risk_percent,
        mean_observed_risk_percent=overall.mean_observed_risk_percent,
        mean_absolute_error_percent=overall.mean_absolute_error_percent,
        signed_bias_percent=overall.signed_bias_percent,
        positive_outcome_rate=overall.positive_outcome_rate,
        mean_epistemic_doubt_score=mean_doubt,
        is_clinically_validated=False,
        by_domain=domain_items,
        by_model_version=version_items,
    )


def get_counterfactuals_summary(db: Session) -> CounterfactualsSummaryResponse:
    """Aggregate read-only counterfactual scenario metrics preserving unvalidated status."""
    repo = AdminClinicalAuditRepository(db)
    records: List[CounterfactualScenarioRecord] = repo.list_counterfactual_scenarios()

    status_counts: Dict[str, int] = defaultdict(int)
    domain_counts: Dict[str, int] = defaultdict(int)
    intervention_counts: Dict[str, int] = defaultdict(int)
    unsupported_counts: Dict[str, int] = defaultdict(int)
    scenarios_with_warnings = 0
    total_warnings = 0
    doubt_scores: List[float] = []

    for rec in records:
        status_counts[rec.status] += 1
        domain_counts[rec.disease_domain] += 1
        doubt_scores.append(float(rec.epistemic_doubt_score or 0.0))

        payload = rec.scenario_payload if isinstance(rec.scenario_payload, dict) else {}
        warnings = payload.get("preserved_safety_warnings")
        if isinstance(warnings, list) and len(warnings) > 0:
            scenarios_with_warnings += 1
            total_warnings += len(warnings)

        evaluated = payload.get("interventions_evaluated")
        if isinstance(evaluated, list) and evaluated:
            for item in evaluated:
                if not isinstance(item, dict):
                    continue
                itype = str(item.get("intervention_type") or "unknown")
                intervention_counts[itype] += 1
                if item.get("supported") is False or item.get("status") in ("unsupported", "invalid"):
                    unsupported_counts[itype] += 1
        else:
            for item in (rec.interventions_input or []):
                if isinstance(item, dict):
                    itype = str(item.get("intervention_type") or "unknown")
                    intervention_counts[itype] += 1

    mean_doubt = round(sum(doubt_scores) / len(doubt_scores), 4) if doubt_scores else None

    return CounterfactualsSummaryResponse(
        total_scenarios=len(records),
        is_clinically_validated=False,
        status_breakdown=dict(sorted(status_counts.items())),
        domain_breakdown=dict(sorted(domain_counts.items())),
        intervention_counts=dict(sorted(intervention_counts.items())),
        unsupported_intervention_counts=dict(sorted(unsupported_counts.items())),
        scenarios_with_safety_warnings=scenarios_with_warnings,
        total_preserved_safety_warnings=total_warnings,
        mean_epistemic_doubt_score=mean_doubt,
    )
