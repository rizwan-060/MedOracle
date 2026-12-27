"""Admin system health, DB integrity, session repair, and cache remediation services (Step 16.2)."""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Optional

from alembic.config import Config
from alembic.script import ScriptDirectory
from sqlalchemy.orm import Session

from app.core.cache import CacheManager
from app.core.redis import RedisSessionAndDebateStore
from app.database.repositories import AdminSystemRepository
from app.schemas.admin import (
    AdminDbHealthResponse,
    CacheFlushResponse,
    DbIntegritySummary,
    RepairSessionsResponse,
)
from app.services.admin.audit_service import record_admin_action

BACKEND_DIR = Path(__file__).resolve().parents[3]


def get_alembic_head_revision() -> Optional[str]:
    """Read the Alembic head revision from migrations/ without shelling out."""
    try:
        alembic_ini = BACKEND_DIR / "alembic.ini"
        migrations_dir = BACKEND_DIR / "migrations"
        cfg = Config(str(alembic_ini))
        cfg.set_main_option("script_location", str(migrations_dir))
        script = ScriptDirectory.from_config(cfg)
        return script.get_current_head()
    except Exception:
        return None


def get_db_and_cache_health(
    db: Session,
    *,
    timeout_minutes: int = 15,
    cache_manager: Optional[CacheManager] = None,
) -> AdminDbHealthResponse:
    """Inspect DB connectivity, Alembic revision drift, integrity anomalies, and cache telemetry."""
    repo = AdminSystemRepository(db)
    cache = cache_manager or CacheManager.get_instance()
    redis_store = RedisSessionAndDebateStore(cache_manager=cache)

    db_connected = repo.ping_db()
    current_rev = repo.get_alembic_current_revision() if db_connected else None
    head_rev = get_alembic_head_revision()
    up_to_date = bool(current_rev and head_rev and current_rev == head_rev)

    cutoff = datetime.now(timezone.utc) - timedelta(minutes=max(1, timeout_minutes))
    stuck_count = repo.count_stuck_sessions(cutoff) if db_connected else 0
    integrity_dict = repo.get_integrity_summary() if db_connected else {}

    return AdminDbHealthResponse(
        db_connected=db_connected,
        alembic_current_revision=current_rev,
        alembic_head_revision=head_rev,
        alembic_up_to_date=up_to_date,
        timeout_minutes=timeout_minutes,
        stuck_sessions_count=stuck_count,
        integrity_summary=DbIntegritySummary(**integrity_dict),
        cache_stats=cache.get_stats(),
        redis_store_health=redis_store.health_check(),
    )


def repair_stuck_sessions(
    db: Session,
    *,
    admin_user_id: str,
    timeout_minutes: int = 15,
    dry_run: bool = True,
    invalidate_stale_hashes: bool = True,
    cache_manager: Optional[CacheManager] = None,
) -> RepairSessionsResponse:
    """Preview or repair stuck running analysis sessions and record an AdminAuditLog."""
    repo = AdminSystemRepository(db)
    cache = cache_manager or CacheManager.get_instance()
    now = datetime.now(timezone.utc)
    cutoff = now - timedelta(minutes=max(1, timeout_minutes))

    if dry_run:
        stuck_sessions = repo.list_stuck_sessions(cutoff)
        repaired_ids = [s.id for s in stuck_sessions]
        stale_count = repo.count_stale_graph_hashes() if invalidate_stale_hashes else 0
    else:
        repaired_ids, stale_count = repo.repair_stuck_sessions(
            stuck_cutoff=cutoff,
            timeout_minutes=timeout_minutes,
            invalidate_stale_hashes=invalidate_stale_hashes,
            now=now,
        )
        for sid in repaired_ids:
            cache.delete(cache.build_key("session", sid))

    audit_entry = record_admin_action(
        db,
        admin_user_id=admin_user_id,
        action="db.repair_sessions",
        target_type="analysis_sessions",
        target_id="stuck_running",
        details={
            "dry_run": dry_run,
            "timeout_minutes": timeout_minutes,
            "invalidate_stale_hashes": invalidate_stale_hashes,
            "repaired_count": len(repaired_ids),
            "repaired_session_ids": repaired_ids[:50],
            "stale_hashes_invalidated": stale_count,
        },
        outcome="success",
    )

    return RepairSessionsResponse(
        dry_run=dry_run,
        timeout_minutes=timeout_minutes,
        repaired_count=len(repaired_ids),
        repaired_session_ids=repaired_ids,
        stale_hashes_invalidated=stale_count,
        audit_log_id=audit_entry.id,
    )


def _normalize_cache_pattern(app_prefix: str, requested_prefix: Optional[str]) -> str:
    """Build a safe app-scoped glob pattern for cache key deletion."""
    if requested_prefix is None:
        return f"{app_prefix}:*"

    cleaned = requested_prefix.strip()
    if not cleaned:
        return f"{app_prefix}:*"

    if any(ch.isspace() for ch in cleaned) or "\x00" in cleaned:
        raise ValueError("Cache prefix must not contain whitespace or control characters.")

    cleaned = cleaned.rstrip("*")
    if not cleaned or cleaned == app_prefix or cleaned == f"{app_prefix}:":
        return f"{app_prefix}:*"

    if cleaned.startswith(f"{app_prefix}:"):
        return f"{cleaned}*"

    cleaned = cleaned.lstrip(":")
    return f"{app_prefix}:{cleaned}*"


def flush_cache(
    db: Session,
    *,
    admin_user_id: str,
    prefix: Optional[str] = None,
    cache_manager: Optional[CacheManager] = None,
) -> CacheFlushResponse:
    """Flush matching application cache keys via CacheManager and record an AdminAuditLog."""
    cache = cache_manager or CacheManager.get_instance()
    pattern = _normalize_cache_pattern(cache.prefix, prefix)
    keys_deleted = cache.delete_pattern(pattern)

    audit_entry = record_admin_action(
        db,
        admin_user_id=admin_user_id,
        action="cache.flush",
        target_type="cache",
        target_id=pattern,
        details={
            "prefix_requested": prefix,
            "pattern": pattern,
            "backend": cache.backend_type,
            "keys_deleted": keys_deleted,
        },
        outcome="success",
    )

    return CacheFlushResponse(
        status="flushed",
        backend=cache.backend_type,
        pattern=pattern,
        keys_deleted=keys_deleted,
        audit_log_id=audit_entry.id,
    )
