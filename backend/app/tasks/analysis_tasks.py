"""Celery task definitions and dispatcher for multi-agent clinical analyses (Step 15.2)."""

from __future__ import annotations

import logging
import threading
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any, Callable, Dict, Optional, Tuple

from celery.exceptions import SoftTimeLimitExceeded
from fastapi import BackgroundTasks
from sqlalchemy import and_, or_, update
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.redis import RedisSessionAndDebateStore
from app.database.models import AnalysisSession
from app.database.session import SessionLocal
from app.graph.workflow import run_clinical_graph
from app.tasks.celery_app import (
    ANALYSIS_TASK_NAME,
    celery_app,
    celery_health_check,
    is_celery_broker_configured,
)

logger = logging.getLogger("medoracle.tasks.analysis")

DEFAULT_EXECUTION_LEASE_SECONDS = 360

RETRYABLE_EXCEPTIONS: Tuple[type[BaseException], ...] = (
    ConnectionError,
    TimeoutError,
    OSError,
)
PERMANENT_EXCEPTIONS: Tuple[type[BaseException], ...] = (
    ValueError,
    TypeError,
    PermissionError,
)

# Process-local fallback claim registry used only when no DB row exists.
_LOCAL_CLAIM_LOCK = threading.Lock()
_LOCAL_CLAIMS: Dict[str, Tuple[str, datetime, str]] = {}


def _build_store() -> RedisSessionAndDebateStore:
    return RedisSessionAndDebateStore()


def _utc_now() -> datetime:
    return datetime.now(timezone.utc)


def _ensure_aware(dt: Optional[datetime]) -> Optional[datetime]:
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt


def _claim_db_execution(
    session_factory: Callable[[], Session],
    session_id: str,
    user_id: str,
    claim_token: str,
    lease_seconds: int = DEFAULT_EXECUTION_LEASE_SECONDS,
) -> Tuple[str, Optional[Dict[str, Any]]]:
    """Atomically claim an AnalysisSession in PostgreSQL/SQLite using a lease & fencing token."""
    db: Optional[Session] = None
    now = _utc_now()
    stale_cutoff = now - timedelta(seconds=max(1, lease_seconds))
    expected_phase = f"running:{claim_token}"

    try:
        db = session_factory()
        existing = db.get(AnalysisSession, session_id)
        if existing is None:
            return "no_db_row", None
        if existing.user_id != user_id:
            return "forbidden", None

        # Atomic conditional claim: only pending, retrying, failed, or expired-lease running rows.
        stmt = (
            update(AnalysisSession)
            .where(
                AnalysisSession.id == session_id,
                AnalysisSession.user_id == user_id,
                or_(
                    AnalysisSession.status.in_(("pending", "retrying", "failed")),
                    and_(
                        AnalysisSession.status == "running",
                        AnalysisSession.updated_at <= stale_cutoff,
                    ),
                ),
            )
            .values(
                status="running",
                current_phase=expected_phase,
                progress_percent=10,
                error_message=None,
                updated_at=now,
            )
            .execution_options(synchronize_session=False)
        )
        res = db.execute(stmt)
        db.commit()

        if res.rowcount == 1:
            return "claimed", None

        # Claim did not succeed; inspect authoritative state.
        db.expire_all()
        refreshed = db.get(AnalysisSession, session_id)
        if refreshed is None:
            return "no_db_row", None
        if refreshed.user_id != user_id:
            return "forbidden", None
        if refreshed.status == "completed":
            return "already_completed", {
                "session_id": session_id,
                "user_id": user_id,
                "status": "completed",
                "skipped_duplicate": True,
                "consensus_reached": bool(refreshed.consensus_verdict),
            }
        if refreshed.status == "running":
            return "already_running", {
                "session_id": session_id,
                "user_id": user_id,
                "status": "running",
                "skipped_duplicate": True,
                "in_progress": True,
            }
        return "claim_rejected", None
    except Exception:
        if db is not None:
            try:
                db.rollback()
            except Exception:
                pass
        raise
    finally:
        if db is not None:
            db.close()


def _finalize_db_execution(
    session_factory: Callable[[], Session],
    session_id: str,
    user_id: str,
    claim_token: str,
    *,
    status: str,
    current_phase: str,
    progress_percent: int,
    error_message: Optional[str] = None,
    consensus_verdict: Optional[Dict[str, Any]] = None,
    reasoning_graph: Optional[Dict[str, Any]] = None,
) -> str:
    """Fenced conditional update ensuring stale workers cannot overwrite newer claims.

    Returns: 'updated', 'no_db_row', 'stale_claim', or 'db_error'.
    """
    db: Optional[Session] = None
    now = _utc_now()
    expected_phase = f"running:{claim_token}"

    values: Dict[str, Any] = {
        "status": status,
        "current_phase": current_phase,
        "progress_percent": progress_percent,
        "error_message": error_message,
        "updated_at": now,
    }
    if status == "completed":
        values["completed_at"] = now
    if consensus_verdict is not None:
        values["consensus_verdict"] = consensus_verdict
    if reasoning_graph is not None:
        values["reasoning_graph"] = reasoning_graph

    try:
        db = session_factory()
        existing = db.get(AnalysisSession, session_id)
        if existing is None:
            return "no_db_row"

        stmt = (
            update(AnalysisSession)
            .where(
                AnalysisSession.id == session_id,
                AnalysisSession.user_id == user_id,
                AnalysisSession.status == "running",
                AnalysisSession.current_phase == expected_phase,
            )
            .values(**values)
            .execution_options(synchronize_session=False)
        )
        res = db.execute(stmt)
        db.commit()
        if res.rowcount == 1:
            return "updated"
        return "stale_claim"
    except Exception as exc:
        if db is not None:
            try:
                db.rollback()
            except Exception:
                pass
        logger.exception("DB finalization failed for session=%s: %s", session_id, exc)
        return "db_error"
    finally:
        if db is not None:
            db.close()


def _safe_redis_update(
    cache_store: RedisSessionAndDebateStore,
    session_id: str,
    user_id: str,
    *,
    status: str,
    current_phase: str,
    progress_percent: int,
    extra: Optional[Dict[str, Any]] = None,
    allow_reconcile_completed: bool = False,
) -> bool:
    """Update Redis session progress while respecting terminal-state & tenant guards."""
    try:
        existing = cache_store.get_session_state(session_id, user_id)
        if (
            isinstance(existing, dict)
            and existing.get("status") == "completed"
            and status != "completed"
            and not allow_reconcile_completed
        ):
            return True

        if existing is None:
            return cache_store.set_session_state(
                session_id,
                user_id,
                {
                    "status": status,
                    "current_phase": current_phase,
                    "progress_percent": progress_percent,
                    **(extra or {}),
                },
            )

        updated = cache_store.update_session_progress(
            session_id,
            user_id,
            status=status,
            current_phase=current_phase,
            progress_percent=progress_percent,
            extra=extra,
        )
        return updated is not None
    except Exception as exc:
        logger.warning("Redis progress update failed for session=%s: %s", session_id, exc)
        return False


def _reconcile_redis_from_db(
    cache_store: RedisSessionAndDebateStore,
    session_id: str,
    user_id: str,
    db_result: Dict[str, Any],
) -> bool:
    """Repair stale/missing Redis state when PostgreSQL already holds a completed result."""
    return _safe_redis_update(
        cache_store,
        session_id,
        user_id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        extra={
            "consensus_reached": bool(db_result.get("consensus_reached")),
            "reconciled_from_db": True,
        },
        allow_reconcile_completed=True,
    )


def _claim_local_fallback(
    session_id: str,
    user_id: str,
    claim_token: str,
    lease_seconds: int,
) -> str:
    """Thread-safe fallback claim used only when no durable DB row exists."""
    now = _utc_now()
    with _LOCAL_CLAIM_LOCK:
        entry = _LOCAL_CLAIMS.get(session_id)
        if entry is not None:
            owner, expires_at, status = entry
            if owner != user_id:
                return "forbidden"
            if status == "completed":
                return "already_completed"
            if status == "running" and expires_at > now:
                return "already_running"
        _LOCAL_CLAIMS[session_id] = (
            user_id,
            now + timedelta(seconds=max(1, lease_seconds)),
            "running",
        )
        return "claimed"


def _finalize_local_fallback(session_id: str, user_id: str, status: str) -> None:
    with _LOCAL_CLAIM_LOCK:
        entry = _LOCAL_CLAIMS.get(session_id)
        if entry is not None and entry[0] == user_id:
            if status == "completed":
                _LOCAL_CLAIMS[session_id] = (user_id, _utc_now(), "completed")
            else:
                _LOCAL_CLAIMS.pop(session_id, None)


def execute_multi_agent_analysis(
    session_id: str,
    user_id: str,
    state_payload: Dict[str, Any],
    *,
    include_consensus: bool = True,
    store: Optional[RedisSessionAndDebateStore] = None,
    session_factory: Optional[Callable[[], Session]] = None,
    reraise_retryable: bool = False,
    can_retry: bool = False,
    lease_seconds: int = DEFAULT_EXECUTION_LEASE_SECONDS,
) -> Dict[str, Any]:
    """Run LangGraph multi-agent pipeline with atomic claim, lease fencing, and DB/Redis sync."""
    if not session_id or not user_id:
        raise ValueError("session_id and user_id are required")

    cache_store = store or _build_store()
    factory = session_factory or SessionLocal
    claim_token = uuid.uuid4().hex[:16]

    # 1. Atomic execution claim in PostgreSQL (authoritative)
    try:
        claim_status, existing_result = _claim_db_execution(
            factory,
            session_id,
            user_id,
            claim_token,
            lease_seconds=lease_seconds,
        )
    except Exception as exc:
        logger.exception("Database unavailable during execution claim for session=%s", session_id)
        return {
            "session_id": session_id,
            "user_id": user_id,
            "status": "failed",
            "error": f"Database unavailable during claim: {exc}",
            "retryable": True,
        }

    if claim_status == "forbidden":
        raise PermissionError(f"Tenant {user_id} does not own analysis session {session_id}")
    if claim_status == "already_completed" and existing_result is not None:
        redis_ok = _reconcile_redis_from_db(cache_store, session_id, user_id, existing_result)
        return {**existing_result, "redis_degraded": not redis_ok}
    if claim_status == "already_running" and existing_result is not None:
        return existing_result

    used_local_claim = False
    if claim_status == "no_db_row":
        # Check Redis for completed state, then acquire process-local fallback claim.
        try:
            existing_cache = cache_store.get_session_state(session_id, user_id)
            if isinstance(existing_cache, dict) and existing_cache.get("status") == "completed":
                return {
                    "session_id": session_id,
                    "user_id": user_id,
                    "status": "completed",
                    "skipped_duplicate": True,
                    "consensus_reached": bool(existing_cache.get("consensus_reached")),
                }
        except Exception:
            pass
        local_status = _claim_local_fallback(session_id, user_id, claim_token, lease_seconds)
        if local_status == "forbidden":
            raise PermissionError(f"Tenant {user_id} does not own analysis session {session_id}")
        if local_status == "already_completed":
            return {
                "session_id": session_id,
                "user_id": user_id,
                "status": "completed",
                "skipped_duplicate": True,
            }
        if local_status == "already_running":
            return {
                "session_id": session_id,
                "user_id": user_id,
                "status": "running",
                "skipped_duplicate": True,
                "in_progress": True,
            }
        used_local_claim = True

    graph_state: Dict[str, Any] = {
        **state_payload,
        "session_id": session_id,
        "user_id": user_id,
    }

    redis_ok = _safe_redis_update(
        cache_store,
        session_id,
        user_id,
        status="running",
        current_phase="langgraph_orchestration",
        progress_percent=10,
    )

    try:
        final_state = run_clinical_graph(
            graph_state,  # type: ignore[arg-type]
            include_consensus=include_consensus,
        )
    except SoftTimeLimitExceeded as exc:
        logger.error("Task soft time limit exceeded for session=%s", session_id)
        err_text = "Task soft time limit exceeded"
        _finalize_db_execution(
            factory,
            session_id,
            user_id,
            claim_token,
            status="failed",
            current_phase="timeout",
            progress_percent=100,
            error_message=err_text,
        )
        if used_local_claim:
            _finalize_local_fallback(session_id, user_id, "failed")
        _safe_redis_update(
            cache_store,
            session_id,
            user_id,
            status="failed",
            current_phase="timeout",
            progress_percent=100,
            extra={"error_message": err_text},
        )
        if reraise_retryable:
            raise exc
        return {
            "session_id": session_id,
            "user_id": user_id,
            "status": "failed",
            "error": err_text,
            "retryable": False,
        }
    except Exception as exc:
        is_retryable = isinstance(exc, RETRYABLE_EXCEPTIONS) and not isinstance(
            exc, PERMANENT_EXCEPTIONS
        )
        will_retry = bool(is_retryable and can_retry)
        target_status = "retrying" if will_retry else "failed"
        target_phase = "retrying" if will_retry else "error"
        target_progress = 10 if will_retry else 100
        err_text = str(exc)

        logger.exception(
            "Multi-agent analysis failed for session=%s (retryable=%s, will_retry=%s)",
            session_id,
            is_retryable,
            will_retry,
        )

        _finalize_db_execution(
            factory,
            session_id,
            user_id,
            claim_token,
            status=target_status,
            current_phase=target_phase,
            progress_percent=target_progress,
            error_message=err_text,
        )
        if used_local_claim:
            _finalize_local_fallback(session_id, user_id, target_status)
        _safe_redis_update(
            cache_store,
            session_id,
            user_id,
            status=target_status,
            current_phase=target_phase,
            progress_percent=target_progress,
            extra={"error_message": err_text},
        )

        if reraise_retryable and is_retryable:
            raise
        return {
            "session_id": session_id,
            "user_id": user_id,
            "status": target_status,
            "error": err_text,
            "retryable": is_retryable,
        }

    consensus = final_state.get("consensus_resolution") or final_state.get("consensus_verdict")
    reasoning_graph = final_state.get("reasoning_graph")
    warnings_list = final_state.get("safety_warnings") or []

    db_outcome = _finalize_db_execution(
        factory,
        session_id,
        user_id,
        claim_token,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        consensus_verdict=consensus if isinstance(consensus, dict) else None,
        reasoning_graph=reasoning_graph if isinstance(reasoning_graph, dict) else None,
    )

    if db_outcome == "stale_claim":
        logger.warning(
            "Stale worker claim fenced out for session=%s (claim=%s)",
            session_id,
            claim_token,
        )
        return {
            "session_id": session_id,
            "user_id": user_id,
            "status": "stale_claim_aborted",
            "fenced_out": True,
        }

    if db_outcome == "db_error":
        _safe_redis_update(
            cache_store,
            session_id,
            user_id,
            status="failed",
            current_phase="persistence_error",
            progress_percent=100,
            extra={"error_message": "Database persistence failed after graph execution"},
        )
        return {
            "session_id": session_id,
            "user_id": user_id,
            "status": "failed",
            "error": "Database persistence failed after graph execution",
            "retryable": True,
        }

    if used_local_claim:
        _finalize_local_fallback(session_id, user_id, "completed")

    redis_ok = (
        _safe_redis_update(
            cache_store,
            session_id,
            user_id,
            status="completed",
            current_phase="completed",
            progress_percent=100,
            extra={
                "consensus_reached": bool(consensus),
                "has_safety_warnings": bool(warnings_list),
            },
        )
        and redis_ok
    )

    return {
        "session_id": session_id,
        "user_id": user_id,
        "status": "completed",
        "consensus_reached": bool(consensus),
        "has_safety_warnings": bool(warnings_list),
        "redis_degraded": not redis_ok,
    }


@celery_app.task(
    name=ANALYSIS_TASK_NAME,
    bind=True,
    max_retries=2,
    default_retry_delay=5,
    autoretry_for=RETRYABLE_EXCEPTIONS,
    dont_autoretry_for=PERMANENT_EXCEPTIONS,
    retry_backoff=True,
    retry_backoff_max=60,
    retry_jitter=True,
)
def run_multi_agent_analysis_task(
    self: Any,
    session_id: str,
    user_id: str,
    state_payload: Dict[str, Any],
    include_consensus: bool = True,
) -> Dict[str, Any]:
    """Celery task entrypoint with exponential backoff on transient errors."""
    retries = int(getattr(getattr(self, "request", None), "retries", 0) or 0)
    max_retries = int(getattr(self, "max_retries", 2) or 0)
    return execute_multi_agent_analysis(
        session_id=session_id,
        user_id=user_id,
        state_payload=state_payload,
        include_consensus=include_consensus,
        reraise_retryable=True,
        can_retry=retries < max_retries,
    )


def dispatch_multi_agent_analysis(
    session_id: str,
    user_id: str,
    state_payload: Dict[str, Any],
    *,
    include_consensus: bool = True,
    background_tasks: Optional[BackgroundTasks] = None,
    store: Optional[RedisSessionAndDebateStore] = None,
    session_factory: Optional[Callable[[], Session]] = None,
) -> Dict[str, Any]:
    """Dispatch multi-agent analysis via Celery/Redis or explicit local fallback."""
    if not session_id or not user_id:
        raise ValueError("session_id and user_id are required")

    if is_celery_broker_configured():
        health = celery_health_check()
        if health.get("broker_connected"):
            try:
                async_result = run_multi_agent_analysis_task.delay(
                    session_id,
                    user_id,
                    state_payload,
                    include_consensus,
                )
                return {
                    "dispatch_mode": "celery",
                    "distributed_worker": bool(health.get("workers_available")),
                    "task_id": str(async_result.id),
                    "session_id": session_id,
                    "status": "queued",
                }
            except Exception as exc:
                logger.warning(
                    "Celery dispatch failed for session=%s, falling back locally: %s",
                    session_id,
                    exc,
                )
        else:
            logger.warning(
                "Celery broker unavailable (status=%s) for session=%s; falling back locally",
                health.get("status"),
                session_id,
            )

    if background_tasks is not None:
        background_tasks.add_task(
            execute_multi_agent_analysis,
            session_id,
            user_id,
            state_payload,
            include_consensus=include_consensus,
            store=store,
            session_factory=session_factory,
        )
        return {
            "dispatch_mode": "fastapi_background_tasks",
            "distributed_worker": False,
            "task_id": None,
            "session_id": session_id,
            "status": "queued",
        }

    if get_settings().app_env.lower() == "production":
        raise RuntimeError(
            "Inline execution fallback is disabled in production when Celery broker is unavailable."
        )

    result = execute_multi_agent_analysis(
        session_id,
        user_id,
        state_payload,
        include_consensus=include_consensus,
        store=store,
        session_factory=session_factory,
    )
    return {
        "dispatch_mode": "inline_fallback",
        "distributed_worker": False,
        "task_id": None,
        "session_id": session_id,
        "status": result.get("status", "completed"),
        "result": result,
    }
