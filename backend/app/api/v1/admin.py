"""Admin Panel REST API router (Step 16)."""

from datetime import datetime
from typing import Any, Dict, List, Literal, Optional, Union

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy.orm import Session

from app.core.security import require_admin
from app.database.models import User
from app.database.session import get_db
from app.schemas.admin import (
    AdminAuditLogListResponse,
    AdminDbHealthResponse,
    AdminDoctorImportRequest,
    AdminDoctorImportResponse,
    AdminDoctorListResponse,
    AdminDoctorPurgeSyntheticResponse,
    AdminDoctorVerifyRequest,
    AdminOverviewResponse,
    AdminUserListResponse,
    AdminUserSummary,
    AdminUserUpdateRequest,
    CacheFlushRequest,
    CacheFlushResponse,
    CounterfactualsSummaryResponse,
    FlaggedSessionListResponse,
    RepairSessionsRequest,
    RepairSessionsResponse,
    SessionAuditDetailResponse,
    TrajectoryCalibrationResponse,
)
from app.schemas.doctor import DoctorResponse
from app.services.admin.audit_service import (
    export_admin_audit_logs_csv,
    get_admin_overview,
    list_admin_audit_logs,
)
from app.services.admin.clinical_audit_service import (
    get_counterfactuals_summary,
    get_session_audit,
    get_trajectory_calibration,
    list_flagged_sessions,
)
from app.services.admin.directory_service import (
    SelfDeactivationError,
    import_doctors,
    list_doctors,
    list_users,
    purge_synthetic_doctors,
    update_user_status,
    verify_doctor,
)
from app.services.admin.system_service import (
    flush_cache,
    get_db_and_cache_health,
    repair_stuck_sessions,
)

router = APIRouter(
    prefix="/admin",
    tags=["Admin Panel"],
    dependencies=[Depends(require_admin)],
)


@router.get(
    "/overview",
    response_model=AdminOverviewResponse,
    summary="Admin operational overview and system status (Step 16.1)",
)
def admin_overview(
    stuck_minutes: int = Query(default=15, ge=1, le=1440),
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> AdminOverviewResponse:
    """Return high-level API/DB/Redis/Celery health, session metrics, and recent audit logs."""
    return get_admin_overview(db, stuck_minutes=stuck_minutes)


@router.get(
    "/audit-logs",
    response_model=AdminAuditLogListResponse,
    summary="Read-only paginated admin audit logs with optional CSV/JSON export (Step 16.1)",
)
def get_admin_audit_logs(
    action: Optional[str] = Query(default=None),
    admin_user_id: Optional[str] = Query(default=None),
    target_type: Optional[str] = Query(default=None),
    from_date: Optional[datetime] = Query(default=None),
    to_date: Optional[datetime] = Query(default=None),
    limit: int = Query(default=50, ge=1, le=500),
    offset: int = Query(default=0, ge=0),
    export_format: Literal["json", "csv"] = Query(default="json", alias="format"),
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
):
    """Query immutable admin audit logs with filtering, pagination, and CSV/JSON export."""
    if export_format == "csv":
        csv_content = export_admin_audit_logs_csv(
            db,
            action=action,
            admin_user_id=admin_user_id,
            target_type=target_type,
            from_date=from_date,
            to_date=to_date,
            limit=limit,
            offset=offset,
        )
        return Response(
            content=csv_content,
            media_type="text/csv",
            headers={"Content-Disposition": 'attachment; filename="admin_audit_logs.csv"'},
        )

    return list_admin_audit_logs(
        db,
        action=action,
        admin_user_id=admin_user_id,
        target_type=target_type,
        from_date=from_date,
        to_date=to_date,
        limit=limit,
        offset=offset,
    )


@router.get(
    "/health/db",
    response_model=AdminDbHealthResponse,
    summary="Inspect database connectivity, Alembic revision, integrity anomalies, and cache stats (Step 16.2)",
)
def admin_db_health(
    timeout_minutes: int = Query(default=15, ge=1, le=10080),
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> AdminDbHealthResponse:
    """Return DB health, Alembic revision vs. head, stuck session count, orphan summary, and cache stats."""
    return get_db_and_cache_health(db, timeout_minutes=timeout_minutes)


@router.post(
    "/db/repair-sessions",
    response_model=RepairSessionsResponse,
    summary="Preview or fail stuck running analysis sessions with audit logging (Step 16.2)",
)
def admin_repair_sessions(
    payload: RepairSessionsRequest,
    current_admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> RepairSessionsResponse:
    """Mark stuck running sessions as failed (when dry_run=False), clear stale graph hashes, and log action."""
    return repair_stuck_sessions(
        db,
        admin_user_id=current_admin.id,
        timeout_minutes=payload.timeout_minutes,
        dry_run=payload.dry_run,
        invalidate_stale_hashes=payload.invalidate_stale_hashes,
    )


@router.post(
    "/cache/flush",
    response_model=CacheFlushResponse,
    summary="Flush application cache by prefix or full app namespace (Step 16.2)",
)
def admin_cache_flush(
    payload: CacheFlushRequest,
    current_admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> CacheFlushResponse:
    """Flush matching cache keys via CacheManager and write an AdminAuditLog entry."""
    try:
        return flush_cache(
            db,
            admin_user_id=current_admin.id,
            prefix=payload.prefix,
        )
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=str(exc),
        ) from exc


@router.get(
    "/users",
    response_model=AdminUserListResponse,
    summary="Search and list user accounts with assessment counts (Step 16.3)",
)
def admin_list_users(
    q: Optional[str] = Query(default=None),
    is_active: Optional[bool] = Query(default=None),
    is_verified: Optional[bool] = Query(default=None),
    limit: int = Query(default=50, ge=1, le=500),
    offset: int = Query(default=0, ge=0),
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> AdminUserListResponse:
    """List user summaries without exposing password hashes or secrets."""
    return list_users(
        db,
        q=q,
        is_active=is_active,
        is_verified=is_verified,
        limit=limit,
        offset=offset,
    )


@router.patch(
    "/users/{user_id}",
    response_model=AdminUserSummary,
    summary="Toggle user activation or verification status with audit logging (Step 16.3)",
)
def admin_update_user(
    user_id: str,
    payload: AdminUserUpdateRequest,
    current_admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> AdminUserSummary:
    """Enable/disable or verify a user account while blocking self-deactivation."""
    try:
        return update_user_status(
            db,
            admin_user_id=current_admin.id,
            target_user_id=user_id,
            is_active=payload.is_active,
            is_verified=payload.is_verified,
        )
    except SelfDeactivationError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc
    except LookupError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(exc),
        ) from exc


@router.get(
    "/doctors",
    response_model=AdminDoctorListResponse,
    summary="List and filter doctor directory entries for admin curation (Step 16.3)",
)
def admin_list_doctors(
    is_verified: Optional[bool] = Query(default=None),
    is_synthetic: Optional[bool] = Query(default=None),
    is_active: Optional[bool] = Query(default=None),
    specialty: Optional[str] = Query(default=None),
    city: Optional[str] = Query(default=None),
    limit: int = Query(default=50, ge=1, le=500),
    offset: int = Query(default=0, ge=0),
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> AdminDoctorListResponse:
    """List doctor records filtered by verification, synthetic flag, status, specialty, and city."""
    return list_doctors(
        db,
        is_verified=is_verified,
        is_synthetic=is_synthetic,
        is_active=is_active,
        specialty=specialty,
        city=city,
        limit=limit,
        offset=offset,
    )


@router.patch(
    "/doctors/{doctor_id}/verify",
    response_model=DoctorResponse,
    summary="Verify and curate a doctor directory record (Step 16.3)",
)
def admin_verify_doctor(
    doctor_id: str,
    payload: AdminDoctorVerifyRequest,
    current_admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> DoctorResponse:
    """Update permitted clinician fields, set last_verified_at, enforce is_synthetic=False on verify, and audit."""
    try:
        return verify_doctor(
            db,
            admin_user_id=current_admin.id,
            doctor_id=doctor_id,
            payload=payload,
        )
    except LookupError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(exc),
        ) from exc
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=str(exc),
        ) from exc


@router.delete(
    "/doctors/synthetic",
    response_model=AdminDoctorPurgeSyntheticResponse,
    summary="Purge synthetic doctor records only (Step 16.3)",
)
def admin_purge_synthetic_doctors(
    current_admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> AdminDoctorPurgeSyntheticResponse:
    """Delete records marked is_synthetic=True while preserving real verified doctors."""
    return purge_synthetic_doctors(db, admin_user_id=current_admin.id)


@router.post(
    "/doctors/import",
    response_model=AdminDoctorImportResponse,
    summary="Validated batch JSON import of doctor directory records (Step 16.3)",
)
def admin_import_doctors(
    payload: Union[AdminDoctorImportRequest, List[Dict[str, Any]]],
    current_admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> AdminDoctorImportResponse:
    """Batch upsert doctor records via DoctorCreate and DoctorRepository.upsert_batch with per-row errors."""
    records = payload.doctors if isinstance(payload, AdminDoctorImportRequest) else payload
    if not records:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="At least one doctor record is required for import.",
        )
    return import_doctors(
        db,
        admin_user_id=current_admin.id,
        records=records,
    )


@router.get(
    "/sessions/flagged",
    response_model=FlaggedSessionListResponse,
    summary="Pseudonymous queue of flagged analysis sessions for safety oversight (Step 16.4)",
)
def admin_flagged_sessions(
    reason: Optional[str] = Query(default=None),
    min_doubt: float = Query(default=0.5, ge=0.0, le=1.0),
    urgency_level: Optional[str] = Query(default=None),
    session_status: Optional[str] = Query(default=None, alias="status"),
    limit: int = Query(default=50, ge=1, le=500),
    offset: int = Query(default=0, ge=0),
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> FlaggedSessionListResponse:
    """List flagged sessions (dissent, divergence, high epistemic doubt, safety warnings) without PII."""
    return list_flagged_sessions(
        db,
        reason=reason,
        min_doubt=min_doubt,
        urgency_level=urgency_level,
        status=session_status,
        limit=limit,
        offset=offset,
    )


@router.get(
    "/sessions/{session_id}/audit",
    response_model=SessionAuditDetailResponse,
    summary="Read-only pseudonymous session audit bundle (Step 16.4)",
)
def admin_session_audit(
    session_id: str,
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> SessionAuditDetailResponse:
    """Return pseudonymous patient_ref, AgentOutputs, DebateEvents, reasoning graph, and consensus verdict."""
    try:
        return get_session_audit(db, session_id=session_id)
    except LookupError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(exc),
        ) from exc


@router.get(
    "/trajectory/calibration",
    response_model=TrajectoryCalibrationResponse,
    summary="Aggregated trajectory forecast calibration drift summary (Step 16.4)",
)
def admin_trajectory_calibration(
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> TrajectoryCalibrationResponse:
    """Compare persisted disease trajectory forecasts against subsequent observed outcomes."""
    return get_trajectory_calibration(db)


@router.get(
    "/counterfactuals/summary",
    response_model=CounterfactualsSummaryResponse,
    summary="Aggregated counterfactual scenario oversight summary (Step 16.4)",
)
def admin_counterfactuals_summary(
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> CounterfactualsSummaryResponse:
    """Return read-only summary of counterfactual scenarios with is_clinically_validated=False preserved."""
    return get_counterfactuals_summary(db)
