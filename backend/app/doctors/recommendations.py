"""Production-safe doctor recommendation, eligibility, and ranking engine (Step 14.2)."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Dict, List, Optional, Tuple

from sqlalchemy.orm import Session

from app.database.models import Doctor
from app.database.repositories import DoctorRepository
from app.doctors.proximity import compute_doctor_distance_km, validate_coordinates
from app.doctors.specialty_mapper import (
    SpecialtyMatch,
    SpecialtyMappingResult,
    map_consensus_to_specialties,
)

MANDATORY_DISCLAIMER = (
    "Doctor recommendations are informational only, do not constitute a clinical diagnosis "
    "or treatment plan, and are provided solely to support seeking a qualified healthcare "
    "professional for a second opinion."
)

EMERGENCY_CARE_WARNING = (
    "URGENT / EMERGENCY NOTICE: The clinical consensus indicates an emergent or high-risk "
    "condition. Seek immediate emergency medical evaluation (call local emergency services "
    "or go to the nearest emergency department). Booking a specialist consultation is NOT "
    "a substitute for emergency assessment."
)

_KNOWN_URGENCY_VALUES = frozenset(
    {
        "routine",
        "low",
        "prompt",
        "moderate",
        "urgent",
        "high",
        "emergent",
        "emergency",
        "immediate",
        "undetermined",
        "unknown",
    }
)
_EMERGENCY_URGENCY_VALUES = frozenset({"emergent", "emergency", "immediate"})
_INACTIVE_WARNING_STATES = frozenset({"RESOLVED", "SUPERSEDED"})

# Bayesian rating damping parameters:
# damped_rating = (rating_count * rating + PRIOR_WEIGHT * PRIOR_MEAN) / (rating_count + PRIOR_WEIGHT)
# Prevents a 1-review 5.0 doctor from outranking a 50-review 4.8 doctor.
_RATING_PRIOR_MEAN = 3.5
_RATING_PRIOR_WEIGHT = 5.0


@dataclass(frozen=True)
class RankedDoctor:
    """Doctor ORM record paired with deterministic ranking metadata and match reasons."""

    doctor: Doctor
    distance_km: Optional[float]
    specialty_match: SpecialtyMatch
    bayesian_rating: float
    match_reasons: List[str]


@dataclass(frozen=True)
class RecommendationEngineResult:
    """Complete output of the Step 14.2 recommendation engine."""

    urgency: str
    original_urgency: Optional[str]
    is_emergency: bool
    emergency_warning: Optional[str]
    mapping_result: SpecialtyMappingResult
    total_eligible: int
    matched_before_radius_filter: int
    total_matched_in_scope: int
    returned_count: int
    ranked_doctors: List[RankedDoctor]
    disclaimer: str = MANDATORY_DISCLAIMER


def bayesian_weighted_rating(rating: Optional[float], rating_count: Optional[int]) -> float:
    """Compute Bayesian damped rating without treating missing ratings as 0-star."""
    count = max(0, int(rating_count or 0))
    if rating is None or count == 0:
        return _RATING_PRIOR_MEAN
    return round(
        (count * float(rating) + _RATING_PRIOR_WEIGHT * _RATING_PRIOR_MEAN)
        / (count + _RATING_PRIOR_WEIGHT),
        4,
    )


def resolve_urgency_and_emergency(
    session_urgency: Optional[str],
    consensus_verdict: Optional[Dict[str, Any]],
) -> Tuple[str, Optional[str], bool, Optional[str]]:
    """Preserve authoritative session urgency and distinguish missing vs unknown vs unsupported.

    Emergency status is triggered ONLY by:
    - Authoritative urgency in {'emergent', 'emergency', 'immediate'}, OR
    - An active clinical_safety_warning whose level is 'emergent' (or 'emergency'/'immediate').
    A safety_critical_diagnoses entry or 'urgent' level alone does not escalate to emergency.
    """
    original_urgency = session_urgency if isinstance(session_urgency, str) and session_urgency.strip() else None
    raw = str(session_urgency or "").strip().lower()

    if not raw:
        urgency = "missing"
    elif raw in _KNOWN_URGENCY_VALUES:
        urgency = raw
    else:
        urgency = "unsupported"

    is_emergency = urgency in _EMERGENCY_URGENCY_VALUES
    if isinstance(consensus_verdict, dict):
        warnings = consensus_verdict.get("clinical_safety_warnings") or []
        if isinstance(warnings, list):
            for w in warnings:
                if not isinstance(w, dict):
                    continue
                lifecycle = str(w.get("lifecycle_state") or "ACTIVE").strip().upper()
                if lifecycle in _INACTIVE_WARNING_STATES:
                    continue
                level = str(w.get("level") or "").strip().lower()
                if level in _EMERGENCY_URGENCY_VALUES:
                    is_emergency = True
                    break

    return urgency, original_urgency, is_emergency, (EMERGENCY_CARE_WARNING if is_emergency else None)


def _is_production_eligible(doctor: Doctor) -> bool:
    """Defense-in-depth check enforcing active, verified, non-synthetic, available."""
    return (
        bool(doctor.is_active)
        and bool(doctor.is_verified)
        and not bool(doctor.is_synthetic)
        and bool(doctor.is_available)
    )


def recommend_doctors_for_consensus(
    db: Session,
    *,
    consensus_verdict: Optional[Dict[str, Any]],
    session_urgency: Optional[str],
    patient_lat: Optional[float] = None,
    patient_lng: Optional[float] = None,
    radius_km: float = 25.0,
    offset: int = 0,
    limit: int = 5,
) -> RecommendationEngineResult:
    """Match, filter, and deterministically rank verified doctors for a consensus verdict.

    Execution order:
    1. Validate coordinates & radius.
    2. Preserve authoritative urgency and check emergent-level warnings.
    3. Resolve specialties deterministically from consensus.
    4. Query production-eligible doctors (active, verified, non-synthetic, available).
    5. Apply geographic radius filter when patient coordinates are supplied.
    6. Rank all eligible in-scope candidates deterministically.
    7. Paginate (offset, limit) after ranking.
    """
    has_coords = patient_lat is not None or patient_lng is not None
    if has_coords:
        if patient_lat is None or patient_lng is None:
            raise ValueError("Both patient_lat and patient_lng must be provided together.")
        validate_coordinates(patient_lat, patient_lng)
    if radius_km <= 0.0 or radius_km > 500.0:
        raise ValueError("radius_km must be between 0 (exclusive) and 500.")

    urgency, original_urgency, is_emergency, emergency_warning = resolve_urgency_and_emergency(
        session_urgency, consensus_verdict
    )
    mapping_result = map_consensus_to_specialties(consensus_verdict)

    repo = DoctorRepository(db)
    total_eligible = repo.count_doctors(
        is_active=True,
        is_verified=True,
        include_synthetic=False,
        is_available=True,
    )

    if not mapping_result.matches:
        return RecommendationEngineResult(
            urgency=urgency,
            original_urgency=original_urgency,
            is_emergency=is_emergency,
            emergency_warning=emergency_warning,
            mapping_result=mapping_result,
            total_eligible=total_eligible,
            matched_before_radius_filter=0,
            total_matched_in_scope=0,
            returned_count=0,
            ranked_doctors=[],
        )

    candidates_by_id: Dict[str, Tuple[Doctor, SpecialtyMatch]] = {}

    for match in mapping_result.matches:
        docs = repo.list_verified_active_doctors(
            specialty=match.specialty_key,
            is_available=True,
            limit=500,
        )
        for doc in docs:
            if not _is_production_eligible(doc):
                continue
            existing = candidates_by_id.get(doc.id)
            if existing is None or match.priority < existing[1].priority:
                candidates_by_id[doc.id] = (doc, match)

    matched_before_radius = len(candidates_by_id)
    ranked_all: List[RankedDoctor] = []
    for doc, match in candidates_by_id.values():
        dist_km = compute_doctor_distance_km(
            patient_lat, patient_lng, doc.latitude, doc.longitude
        )
        if has_coords:
            # Records without valid coordinates are never fabricated as nearby.
            if dist_km is None or dist_km > radius_km:
                continue

        b_rating = bayesian_weighted_rating(doc.rating, doc.rating_count)
        reasons = [match.reason]
        if dist_km is not None:
            reasons.append(f"Located {dist_km:.2f} km from provided coordinates (within {radius_km:.0f} km).")
        if doc.rating is not None and (doc.rating_count or 0) > 0:
            reasons.append(f"Directory rating {doc.rating:.1f}/5.0 ({doc.rating_count} reviews).")

        ranked_all.append(
            RankedDoctor(
                doctor=doc,
                distance_km=dist_km,
                specialty_match=match,
                bayesian_rating=b_rating,
                match_reasons=reasons,
            )
        )

    ranked_all.sort(
        key=lambda r: (
            r.specialty_match.priority,
            r.distance_km if r.distance_km is not None else 0.0,
            -r.bayesian_rating,
            -(r.doctor.rating_count or 0),
            r.doctor.id,
        )
    )

    total_in_scope = len(ranked_all)
    safe_offset = max(0, offset)
    safe_limit = max(1, min(limit, 50))
    paged = ranked_all[safe_offset : safe_offset + safe_limit]

    return RecommendationEngineResult(
        urgency=urgency,
        original_urgency=original_urgency,
        is_emergency=is_emergency,
        emergency_warning=emergency_warning,
        mapping_result=mapping_result,
        total_eligible=total_eligible,
        matched_before_radius_filter=matched_before_radius,
        total_matched_in_scope=total_in_scope,
        returned_count=len(paged),
        ranked_doctors=paged,
    )
