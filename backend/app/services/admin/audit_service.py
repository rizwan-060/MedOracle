"""Admin RBAC overview, immutable audit logging, and PII-safe export services (Step 16.1)."""

from __future__ import annotations

import csv
import io
import json
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional

from sqlalchemy.orm import Session

from app.core.redis import RedisSessionAndDebateStore
from app.database.repositories import AdminAuditLogRepository, AdminOverviewRepository
from app.schemas.admin import (
    AdminAuditLogEntry,
    AdminAuditLogListResponse,
    AdminOverviewResponse,
)
from app.tasks.celery_app import celery_health_check

_SENSITIVE_DETAIL_KEYS = {
    "password",
    "hashed_password",
    "token",
    "access_token",
    "refresh_token",
    "secret",
    "email",
    "full_name",
    "patient_name",
    "phone",
    "contact_phone",
    "address",
    "ssn",
}


def sanitize_audit_details(details: Optional[Dict[str, Any]]) -> Dict[str, Any]:
    """Recursively strip PII and secret fields before persisting admin audit details."""
    if not details:
        return {}
    cleaned: Dict[str, Any] = {}
    for key, value in details.items():
        if str(key).lower() in _SENSITIVE_DETAIL_KEYS:
            continue
        if isinstance(value, dict):
            cleaned[key] = sanitize_audit_details(value)
        elif isinstance(value, list):
            cleaned[key] = [
                sanitize_audit_details(item) if isinstance(item, dict) else item
                for item in value
            ]
        else:
            cleaned[key] = value
    return cleaned


def _csv_safe_cell(value: Any) -> str:
    """Neutralize leading spreadsheet formula characters and stringify values safely."""
    text = json.dumps(value, default=str) if isinstance(value, (dict, list)) else str(value or "")
    if text and text[0] in ("=", "+", "-", "@"):
        return f"'{text}"
    return text


def record_admin_action(
    db: Session,
    *,
    admin_user_id: str,
    action: str,
    target_type: str,
    target_id: Optional[str] = None,
    details: Optional[Dict[str, Any]] = None,
    outcome: str = "success",
) -> AdminAuditLogEntry:
    """Persist an append-only AdminAuditLog record with sanitized metadata."""
    repo = AdminAuditLogRepository(db)
    entry = repo.create(
        admin_user_id=admin_user_id,
        action=action,
        target_type=target_type,
        target_id=target_id,
        details=sanitize_audit_details(details),
        outcome=outcome,
    )
    return AdminAuditLogEntry.model_validate(entry)


def get_admin_overview(
    db: Session,
    *,
    stuck_minutes: int = 15,
) -> AdminOverviewResponse:
    """Aggregate health checks, active/stuck/flagged session counts, and recent audit logs."""
    overview_repo = AdminOverviewRepository(db)
    audit_repo = AdminAuditLogRepository(db)

    db_ok = overview_repo.ping_db()
    cutoff = datetime.now(timezone.utc) - timedelta(minutes=max(1, stuck_minutes))
    counts = overview_repo.get_session_counts(cutoff)

    redis_health = RedisSessionAndDebateStore().health_check()
    celery_health = celery_health_check()
    recent_logs = [
        AdminAuditLogEntry.model_validate(item)
        for item in audit_repo.list_recent(limit=10)
    ]

    from app.services.llm_service import get_llm_telemetry_tracker

    llm_stats = get_llm_telemetry_tracker().snapshot()

    return AdminOverviewResponse(
        api_status="healthy",
        db_status="healthy" if db_ok else "unhealthy",
        redis_status=str(redis_health.get("status", "unknown")),
        celery_status=str(celery_health.get("status", "unknown")),
        active_sessions=counts["active_sessions"],
        stuck_sessions=counts["stuck_sessions"],
        flagged_sessions=counts["flagged_sessions"],
        llm_error_rate=float(llm_stats.get("error_rate", 0.0)),
        recent_audit_logs=recent_logs,
    )


def list_admin_audit_logs(
    db: Session,
    *,
    action: Optional[str] = None,
    admin_user_id: Optional[str] = None,
    target_type: Optional[str] = None,
    from_date: Optional[datetime] = None,
    to_date: Optional[datetime] = None,
    limit: int = 50,
    offset: int = 0,
) -> AdminAuditLogListResponse:
    """Return filtered, paginated read-only admin audit log entries."""
    repo = AdminAuditLogRepository(db)
    items, total = repo.list_logs(
        action=action,
        admin_user_id=admin_user_id,
        target_type=target_type,
        from_date=from_date,
        to_date=to_date,
        limit=limit,
        offset=offset,
    )
    entries = [AdminAuditLogEntry.model_validate(item) for item in items]
    return AdminAuditLogListResponse(
        items=entries,
        total=total,
        limit=limit,
        offset=offset,
        has_more=(offset + len(entries)) < total,
    )


def export_admin_audit_logs_csv(
    db: Session,
    *,
    action: Optional[str] = None,
    admin_user_id: Optional[str] = None,
    target_type: Optional[str] = None,
    from_date: Optional[datetime] = None,
    to_date: Optional[datetime] = None,
    limit: int = 500,
    offset: int = 0,
) -> str:
    """Serialize filtered admin audit log entries to CSV without patient PII."""
    result = list_admin_audit_logs(
        db,
        action=action,
        admin_user_id=admin_user_id,
        target_type=target_type,
        from_date=from_date,
        to_date=to_date,
        limit=limit,
        offset=offset,
    )
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(
        ["id", "admin_user_id", "action", "target_type", "target_id", "outcome", "details", "created_at"]
    )
    for item in result.items:
        writer.writerow(
            [
                _csv_safe_cell(item.id),
                _csv_safe_cell(item.admin_user_id),
                _csv_safe_cell(item.action),
                _csv_safe_cell(item.target_type),
                _csv_safe_cell(item.target_id),
                _csv_safe_cell(item.outcome),
                _csv_safe_cell(sanitize_audit_details(item.details)),
                _csv_safe_cell(item.created_at.isoformat()),
            ]
        )
    return buf.getvalue()
