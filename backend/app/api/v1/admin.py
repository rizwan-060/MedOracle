"""Admin Panel REST API router (Step 16)."""

from datetime import datetime
from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy.orm import Session

from app.core.security import require_admin
from app.database.models import User
from app.database.session import get_db
from app.schemas.admin import (
    AdminAuditLogListResponse,
    AdminDbHealthResponse,
    AdminOverviewResponse,
    CacheFlushRequest,
    CacheFlushResponse,
    RepairSessionsRequest,
    RepairSessionsResponse,
)
from app.services.admin.audit_service import (
    export_admin_audit_logs_csv,
    get_admin_overview,
    list_admin_audit_logs,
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
