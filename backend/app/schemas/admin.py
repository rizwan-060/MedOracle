"""Pydantic v2 schemas for Admin Panel APIs (Step 16)."""

from datetime import datetime
from typing import Any, Dict, List, Literal, Optional
from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.schemas.doctor import DoctorResponse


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


class DbIntegritySummary(BaseModel):
    """Read-only integrity summary of orphan or inconsistent records (Step 16.2)."""

    sessions_missing_user: int = 0
    agent_outputs_missing_session: int = 0
    risk_results_unlinked_session: int = 0
    completed_sessions_missing_verdict: int = 0
    sessions_with_stale_graph_hash: int = 0
    doctors_invalid_coordinates: int = 0
    total_anomalies: int = 0


class AdminDbHealthResponse(BaseModel):
    """Database, Alembic revision, integrity, and cache health diagnostics (Step 16.2)."""

    db_connected: bool
    alembic_current_revision: str | None = None
    alembic_head_revision: str | None = None
    alembic_up_to_date: bool
    timeout_minutes: int
    stuck_sessions_count: int
    integrity_summary: DbIntegritySummary
    cache_stats: Dict[str, Any]
    redis_store_health: Dict[str, Any]


class RepairSessionsRequest(BaseModel):
    """Request payload for repairing stuck running analysis sessions (Step 16.2)."""

    timeout_minutes: int = Field(default=15, ge=1, le=10080)
    dry_run: bool = True
    invalidate_stale_hashes: bool = True


class RepairSessionsResponse(BaseModel):
    """Result of stuck analysis session repair or dry-run preview (Step 16.2)."""

    dry_run: bool
    timeout_minutes: int
    repaired_count: int
    repaired_session_ids: List[str]
    stale_hashes_invalidated: int
    audit_log_id: str


class CacheFlushRequest(BaseModel):
    """Request payload for scoped or full application cache flush (Step 16.2)."""

    prefix: str | None = Field(default=None, max_length=200)


class CacheFlushResponse(BaseModel):
    """Result of admin cache flush operation (Step 16.2)."""

    status: str
    backend: str
    pattern: str
    keys_deleted: int
    audit_log_id: str


class AdminUserSummary(BaseModel):
    """Admin-facing user summary without secrets or password hashes (Step 16.3)."""

    id: str
    email: str
    full_name: str
    role: str
    is_active: bool
    is_verified: bool
    is_admin: bool
    assessment_count: int = 0
    created_at: datetime
    updated_at: datetime


class AdminUserListResponse(BaseModel):
    """Paginated list of user summaries for admin management (Step 16.3)."""

    items: List[AdminUserSummary]
    total: int
    limit: int
    offset: int
    has_more: bool


class AdminUserUpdateRequest(BaseModel):
    """Request payload for toggling user activation or verification flags (Step 16.3)."""

    is_active: Optional[bool] = None
    is_verified: Optional[bool] = None

    @model_validator(mode="after")
    def validate_non_empty_patch(self) -> "AdminUserUpdateRequest":
        if self.is_active is None and self.is_verified is None:
            raise ValueError("At least one of 'is_active' or 'is_verified' must be provided.")
        return self


class AdminDoctorListResponse(BaseModel):
    """Paginated list of doctor directory entries for admin curation (Step 16.3)."""

    items: List[DoctorResponse]
    total: int
    limit: int
    offset: int
    has_more: bool


class AdminDoctorVerifyRequest(BaseModel):
    """Permitted fields for admin clinician verification and curation (Step 16.3)."""

    specialty: Optional[str] = Field(None, min_length=1, max_length=100)
    hospital_clinic: Optional[str] = Field(None, min_length=1, max_length=255)
    city: Optional[str] = Field(None, min_length=1, max_length=100)
    area: Optional[str] = Field(None, min_length=1, max_length=150)
    latitude: Optional[float] = Field(None, ge=-90.0, le=90.0)
    longitude: Optional[float] = Field(None, ge=-180.0, le=180.0)
    is_verified: Optional[bool] = None
    is_active: Optional[bool] = None


class AdminDoctorPurgeSyntheticResponse(BaseModel):
    """Result of purging synthetic doctor directory records (Step 16.3)."""

    deleted_count: int
    audit_log_id: str


class AdminDoctorImportRequest(BaseModel):
    """Batch JSON import payload for doctor directory entries (Step 16.3)."""

    doctors: List[Dict[str, Any]] = Field(..., min_length=1, max_length=1000)


class AdminDoctorImportError(BaseModel):
    """Per-row validation error during batch doctor import."""

    index: int
    id: str | None = None
    error: str


class AdminDoctorImportResponse(BaseModel):
    """Summary of validated batch doctor import (Step 16.3)."""

    inserted: int
    updated: int
    skipped: int
    failed: int
    errors: List[AdminDoctorImportError] = Field(default_factory=list)
    audit_log_id: str
