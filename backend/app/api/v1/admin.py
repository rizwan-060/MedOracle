"""Admin Panel REST API router (Step 16)."""

from datetime import datetime
from typing import Literal, Optional

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.orm import Session

from app.core.security import require_admin
from app.database.models import User
from app.database.session import get_db
from app.schemas.admin import AdminAuditLogListResponse, AdminOverviewResponse
from app.services.admin.audit_service import (
    export_admin_audit_logs_csv,
    get_admin_overview,
    list_admin_audit_logs,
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
