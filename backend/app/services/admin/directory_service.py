"""Admin user account management and doctor directory curation services (Step 16.3)."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any, Dict, List, Optional

from sqlalchemy.orm import Session

from app.database.repositories import AdminDirectoryRepository, DoctorRepository
from app.schemas.admin import (
    AdminDoctorImportError,
    AdminDoctorImportResponse,
    AdminDoctorListResponse,
    AdminDoctorPurgeSyntheticResponse,
    AdminDoctorVerifyRequest,
    AdminUserListResponse,
    AdminUserSummary,
)
from app.schemas.doctor import DoctorResponse
from app.services.admin.audit_service import record_admin_action


class SelfDeactivationError(ValueError):
    """Raised when an administrator attempts to deactivate their own account."""


def _to_user_summary(user: Any, assessment_count: int) -> AdminUserSummary:
    return AdminUserSummary(
        id=user.id,
        email=user.email,
        full_name=user.full_name,
        role=getattr(user, "role", "patient"),
        is_active=user.is_active,
        is_verified=user.is_verified,
        is_admin=bool(getattr(user, "is_admin", False)),
        assessment_count=assessment_count,
        created_at=user.created_at,
        updated_at=user.updated_at,
    )


def list_users(
    db: Session,
    *,
    q: Optional[str] = None,
    is_active: Optional[bool] = None,
    is_verified: Optional[bool] = None,
    limit: int = 50,
    offset: int = 0,
) -> AdminUserListResponse:
    """Return searchable, filterable, paginated user summaries without secrets."""
    repo = AdminDirectoryRepository(db)
    rows, total = repo.list_users(
        q=q,
        is_active=is_active,
        is_verified=is_verified,
        limit=limit,
        offset=offset,
    )
    items = [_to_user_summary(user, count) for user, count in rows]
    return AdminUserListResponse(
        items=items,
        total=total,
        limit=limit,
        offset=offset,
        has_more=(offset + len(items)) < total,
    )


def update_user_status(
    db: Session,
    *,
    admin_user_id: str,
    target_user_id: str,
    is_active: Optional[bool] = None,
    is_verified: Optional[bool] = None,
) -> AdminUserSummary:
    """Toggle user is_active/is_verified flags while blocking self-deactivation."""
    if target_user_id == admin_user_id and is_active is False:
        record_admin_action(
            db,
            admin_user_id=admin_user_id,
            action="user.update",
            target_type="user",
            target_id=target_user_id,
            details={"reason": "blocked_self_deactivation", "is_active": False},
            outcome="failure",
        )
        raise SelfDeactivationError("Administrators cannot deactivate their own account.")

    repo = AdminDirectoryRepository(db)
    updated = repo.update_user_flags(
        target_user_id,
        is_active=is_active,
        is_verified=is_verified,
    )
    if updated is None:
        raise LookupError(f"User '{target_user_id}' not found.")

    user, assessment_count = updated
    record_admin_action(
        db,
        admin_user_id=admin_user_id,
        action="user.update",
        target_type="user",
        target_id=target_user_id,
        details={
            "is_active": user.is_active,
            "is_verified": user.is_verified,
        },
        outcome="success",
    )
    return _to_user_summary(user, assessment_count)


def list_doctors(
    db: Session,
    *,
    is_verified: Optional[bool] = None,
    is_synthetic: Optional[bool] = None,
    is_active: Optional[bool] = None,
    specialty: Optional[str] = None,
    city: Optional[str] = None,
    limit: int = 50,
    offset: int = 0,
) -> AdminDoctorListResponse:
    """List doctor directory entries with admin-level filter flags."""
    repo = AdminDirectoryRepository(db)
    rows, total = repo.list_doctors(
        is_verified=is_verified,
        is_synthetic=is_synthetic,
        is_active=is_active,
        specialty=specialty,
        city=city,
        limit=limit,
        offset=offset,
    )
    items = [DoctorResponse.model_validate(doc) for doc in rows]
    return AdminDoctorListResponse(
        items=items,
        total=total,
        limit=limit,
        offset=offset,
        has_more=(offset + len(items)) < total,
    )


def verify_doctor(
    db: Session,
    *,
    admin_user_id: str,
    doctor_id: str,
    payload: AdminDoctorVerifyRequest,
) -> DoctorResponse:
    """Update permitted clinician fields, mark verification timestamp, and enforce is_synthetic=False."""
    doc_repo = DoctorRepository(db)
    existing = doc_repo.get_by_id(doctor_id)
    if existing is None:
        raise LookupError(f"Doctor '{doctor_id}' not found.")

    updates: Dict[str, Any] = payload.model_dump(exclude_none=True)
    effective_verified = True if payload.is_verified is None else payload.is_verified
    updates["is_verified"] = effective_verified

    if effective_verified:
        updates["last_verified_at"] = datetime.now(timezone.utc)
        updates["is_synthetic"] = False

    updated = doc_repo.update(doctor_id, **updates)
    if updated is None:
        raise LookupError(f"Doctor '{doctor_id}' not found.")

    record_admin_action(
        db,
        admin_user_id=admin_user_id,
        action="doctor.verify",
        target_type="doctor",
        target_id=doctor_id,
        details={
            "is_verified": updated.is_verified,
            "is_synthetic": updated.is_synthetic,
            "is_active": updated.is_active,
            "specialty": updated.specialty,
            "city": updated.city,
        },
        outcome="success",
    )
    return DoctorResponse.model_validate(updated)


def purge_synthetic_doctors(
    db: Session,
    *,
    admin_user_id: str,
) -> AdminDoctorPurgeSyntheticResponse:
    """Delete only synthetic doctor records (is_synthetic=True) and record an audit entry."""
    repo = AdminDirectoryRepository(db)
    deleted_count = repo.purge_synthetic_doctors()

    audit_entry = record_admin_action(
        db,
        admin_user_id=admin_user_id,
        action="doctor.purge_synthetic",
        target_type="doctors",
        target_id="is_synthetic=true",
        details={"deleted_count": deleted_count},
        outcome="success",
    )
    return AdminDoctorPurgeSyntheticResponse(
        deleted_count=deleted_count,
        audit_log_id=audit_entry.id,
    )


def import_doctors(
    db: Session,
    *,
    admin_user_id: str,
    records: List[Dict[str, Any]],
) -> AdminDoctorImportResponse:
    """Validate and upsert batch doctor records using DoctorCreate & DoctorRepository.upsert_batch."""
    doc_repo = DoctorRepository(db)
    summary = doc_repo.upsert_batch(records)

    audit_entry = record_admin_action(
        db,
        admin_user_id=admin_user_id,
        action="doctor.import",
        target_type="doctors",
        target_id="batch",
        details={
            "submitted_count": len(records),
            "inserted": summary["inserted"],
            "updated": summary["updated"],
            "skipped": summary["skipped"],
            "failed": summary["failed"],
        },
        outcome="success",
    )

    errors = [AdminDoctorImportError(**err) for err in summary.get("errors", [])]
    return AdminDoctorImportResponse(
        inserted=summary["inserted"],
        updated=summary["updated"],
        skipped=summary["skipped"],
        failed=summary["failed"],
        errors=errors,
        audit_log_id=audit_entry.id,
    )
