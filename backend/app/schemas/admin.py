"""Pydantic v2 schemas for Admin Panel APIs (Step 16)."""

from datetime import datetime
from typing import Any, Dict, List, Literal
from pydantic import BaseModel, ConfigDict, Field


class AdminAuditLogEntry(BaseModel):
    """Immutable audit log entry returned by admin audit endpoints (no patient PII)."""

    id: str
    admin_user_id: str
    action: str
    target_type: str
    target_id: str | None = None
    details: Dict[str, Any] = Field(default_factory=dict)
    outcome: Literal["success", "failure"] | str = "success"
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class AdminAuditLogListResponse(BaseModel):
    """Paginated list of admin audit log entries."""

    items: List[AdminAuditLogEntry]
    total: int
    limit: int
    offset: int
    has_more: bool


class AdminOverviewResponse(BaseModel):
    """System health, session metrics, and recent audit activity for admin overview."""

    api_status: str
    db_status: str
    redis_status: str
    celery_status: str
    active_sessions: int
    stuck_sessions: int
    flagged_sessions: int
    llm_error_rate: float
    recent_audit_logs: List[AdminAuditLogEntry]
