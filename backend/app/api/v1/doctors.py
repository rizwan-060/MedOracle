"""Doctor recommendation API endpoints (Step 14.2)."""

from __future__ import annotations

from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.core.security import get_current_user
from app.database.models import User
from app.database.repositories import AnalysisSessionRepository
from app.database.session import get_db
from app.doctors.recommendations import recommend_doctors_for_consensus
from app.schemas.doctor import (
    DoctorRecommendationItem,
    DoctorRecommendationResponse,
    SpecialtyMatchSchema,
)

router = APIRouter(prefix="/doctors", tags=["Doctor Recommendations"])


@router.get("/recommendations", response_model=DoctorRecommendationResponse)
def get_doctor_recommendations(
    session_id: Optional[str] = Query(
        None,
        description="Authoritative analysis session ID for consensus-based matching.",
    ),
    lat: Optional[float] = Query(
        None,
        ge=-90.0,
        le=90.0,
        description="Patient latitude (-90 to 90).",
    ),
    lng: Optional[float] = Query(
        None,
        ge=-180.0,
        le=180.0,
        description="Patient longitude (-180 to 180).",
    ),
    radius_km: float = Query(
        25.0,
        gt=0.0,
        le=500.0,
        description="Maximum search radius in km when coordinates are supplied (default 25 km).",
    ),
    offset: int = Query(0, ge=0, description="Pagination offset."),
    limit: int = Query(5, ge=1, le=50, description="Maximum recommendations to return."),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DoctorRecommendationResponse:
    """Return verified, active, non-synthetic doctors matched to the user's consensus verdict."""
    if (lat is None) != (lng is None):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Both 'lat' and 'lng' must be provided together for geographic matching.",
        )

    session_repo = AnalysisSessionRepository(db)
    if session_id is not None:
        session_record = session_repo.get_by_id(session_id)
        if session_record is None or session_record.user_id != current_user.id:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Access denied or analysis session unavailable.",
            )
    else:
        user_sessions = session_repo.list_by_user_id(current_user.id, limit=20)
        session_record = next(
            (s for s in user_sessions if isinstance(s.consensus_verdict, dict) and s.consensus_verdict),
            None,
        )
        if session_record is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="No completed consensus analysis session found for user.",
            )

    if not isinstance(session_record.consensus_verdict, dict) or not session_record.consensus_verdict:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Analysis session does not contain a consensus verdict.",
        )

    result = recommend_doctors_for_consensus(
        db,
        consensus_verdict=session_record.consensus_verdict,
        session_urgency=session_record.urgency_level,
        patient_lat=lat,
        patient_lng=lng,
        radius_km=radius_km,
        offset=offset,
        limit=limit,
    )

    items = [
        DoctorRecommendationItem(
            id=r.doctor.id,
            name=r.doctor.name,
            specialty=r.doctor.specialty,
            specialty_normalized=r.doctor.specialty_normalized,
            sub_specialty=r.doctor.sub_specialty,
            qualification=r.doctor.qualification,
            experience_years=r.doctor.experience_years,
            hospital_clinic=r.doctor.hospital_clinic,
            city=r.doctor.city,
            area=r.doctor.area,
            address=r.doctor.address,
            contact_phone=r.doctor.contact_phone,
            contact_email=r.doctor.contact_email,
            consultation_fee=r.doctor.consultation_fee,
            available_days=r.doctor.available_days or [],
            latitude=r.doctor.latitude,
            longitude=r.doctor.longitude,
            rating=r.doctor.rating,
            rating_count=r.doctor.rating_count,
            is_available=r.doctor.is_available,
            record_source=r.doctor.record_source,
            is_verified=r.doctor.is_verified,
            is_synthetic=r.doctor.is_synthetic,
            last_verified_at=r.doctor.last_verified_at,
            is_active=r.doctor.is_active,
            created_at=r.doctor.created_at,
            updated_at=r.doctor.updated_at,
            distance_km=r.distance_km,
            matched_specialty=r.specialty_match.specialty_label,
            match_reasons=r.match_reasons,
        )
        for r in result.ranked_doctors
    ]

    primary_specialty = (
        result.mapping_result.matches[0].specialty_label
        if result.mapping_result.matches
        else None
    )

    return DoctorRecommendationResponse(
        session_id=session_record.id,
        specialty=primary_specialty,
        matched_specialties=[
            SpecialtyMatchSchema(
                specialty_key=m.specialty_key,
                specialty_label=m.specialty_label,
                source_category=m.source_category,
                source_field=m.source_field,
                reason=m.reason,
            )
            for m in result.mapping_result.matches
        ],
        unmatched_categories=result.mapping_result.unmatched_categories,
        is_uncertain_consensus=result.mapping_result.is_uncertain_consensus,
        uncertainty_state=result.mapping_result.uncertainty_state,
        uncertainty_note=result.mapping_result.uncertainty_note,
        urgency=result.urgency,
        original_urgency=result.original_urgency,
        is_emergency=result.is_emergency,
        emergency_warning=result.emergency_warning,
        total_eligible=result.total_eligible,
        matched_before_radius_filter=result.matched_before_radius_filter,
        total_matched_in_scope=result.total_matched_in_scope,
        returned_count=result.returned_count,
        offset=offset,
        limit=limit,
        doctors=items,
        recommended_doctors=items,
        disclaimer=result.disclaimer,
    )
