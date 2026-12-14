"""Celery task definitions and dispatcher for multi-agent clinical analyses (Step 15.2)."""

from __future__ import annotations

import logging
from typing import Any, Callable, Dict, Optional, Tuple

from celery.exceptions import SoftTimeLimitExceeded
from fastapi import BackgroundTasks
from sqlalchemy.orm import Session

from app.core.redis import RedisSessionAndDebateStore
from app.database.repositories import AnalysisSessionRepository
from app.database.session import SessionLocal
from app.graph.workflow import run_clinical_graph
from app.tasks.celery_app import (
    ANALYSIS_TASK_NAME,
    celery_app,
    celery_health_check,
    is_celery_broker_configured,
)

logger = logging.getLogger("medoracle.tasks.analysis")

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


def _build_store() -> RedisSessionAndDebateStore:
    return RedisSessionAndDebateStore()


def _check_db_session_ownership_and_state(
    session_factory: Callable[[], Session],
    session_id: str,
    user_id: str,
) -> Tuple[str, Optional[Dict[str, Any]]]:
    """Verify DB session ownership and idempotency state without mutating rows."""
    db: Optional[Session] = None
    try:
        db = session_factory()
        repo = AnalysisSessionRepository(db)
        row = repo.get_by_id(session_id)
        if row is None:
            return "not_found", None
        if row.user_id != user_id:
            return "forbidden", None
        if row.status == "completed":
            return "already_completed", {
                "session_id": session_id,
                "user_id": user_id,
                "status": "completed",
                "skipped_duplicate": True,
                "consensus_reached": bool(row.consensus_verdict),
            }
        return "ready", None
    except Exception as exc:
        logger.warning(
            "Unable to inspect DB pre-state for session=%s: %s",
            session_id,
            exc,
        )
        return "db_unavailable", None
    finally:
        if db is not None:
            db.close()


def _update_db_session(
    session_factory: Callable[[], Session],
    session_id: str,
    user_id: str,
    *,
    status: str,
    current_phase: str,
    progress_percent: int,
    error_message: Optional[str] = None,
    results_kwargs: Optional[Dict[str, Any]] = None,
) -> bool:
    """Persist AnalysisSession status/results with strict ownership check and rollback."""
    db: Optional[Session] = None
    try:
        db = session_factory()
        repo = AnalysisSessionRepository(db)
        row = repo.get_by_id(session_id)
        if row is None:
            return True  # No durable DB session row created for ad-hoc runs
        if row.user_id != user_id:
            logger.error(
                "Cross-tenant DB write blocked: session=%s requested_by=%s owner=%s",
                session_id,
                user_id,
                row.user_id,
            )
            return False

        # Terminal-state protection: never overwrite a completed row with non-completed state.
        if row.status == "completed" and status != "completed":
            return True

        repo.update_status(
            session_id=session_id,
            status=status,
            current_phase=current_phase,
            progress_percent=progress_percent,
            error_message=error_message,
        )
        if results_kwargs:
            repo.update_results(session_id, **results_kwargs)
        return True
    except Exception as exc:
        if db is not None:
            try:
                db.rollback()
            except Exception:
                pass
        logger.exception(
            "DB persistence failed for session=%s: %s",
            session_id,
            exc,
        )
        return False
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
) -> bool:
    """Update Redis session progress without bypassing Step 15.1 ownership guards."""
    try:
        existing = cache_store.get_session_state(session_id, user_id)
        if isinstance(existing, dict) and existing.get("status") == "completed" and status != "completed":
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


def execute_multi_agent_analysis(
    session_id: str,
    user_id: str,
    state_payload: Dict[str, Any],
    *,
    include_consensus: bool = True,
    store: Optional[RedisSessionAndDebateStore] = None,
    session_factory: Callable[[], Session] = SessionLocal,
    reraise_retryable: bool = False,
) -> Dict[str, Any]:
    """Run LangGraph multi-agent pipeline with idempotency, tenant isolation, and DB/Redis sync."""
    if not session_id or not user_id:
        raise ValueError("session_id and user_id are required")

    cache_store = store or _build_store()

    # 1. Ownership & idempotency check against Redis & PostgreSQL before running LLM graph.
    db_state, existing_db_result = _check_db_session_ownership_and_state(
        session_factory, session_id, user_id
    )
    if db_state == "forbidden":
        raise PermissionError(f"Tenant {user_id} does not own analysis session {session_id}")
    if db_state == "already_completed" and existing_db_result is not None:
        return existing_db_result

    existing_cache = cache_store.get_session_state(session_id, user_id)
    if isinstance(existing_cache, dict) and existing_cache.get("status") == "completed":
        return {
            "session_id": session_id,
            "user_id": user_id,
            "status": "completed",
            "skipped_duplicate": True,
            "consensus_reached": bool(existing_cache.get("consensus_reached")),
        }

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
    db_ok = _update_db_session(
        session_factory,
        session_id,
        user_id,
        status="running",
        current_phase="langgraph_orchestration",
        progress_percent=10,
    )
    if not db_ok:
        raise RuntimeError(f"Failed to persist initial running state for session {session_id}")

    try:
        final_state = run_clinical_graph(
            graph_state,  # type: ignore[arg-type]
            include_consensus=include_consensus,
        )
    except SoftTimeLimitExceeded as exc:
        logger.error("Task soft time limit exceeded for session=%s", session_id)
        err_text = "Task soft time limit exceeded"
        _safe_redis_update(
            cache_store,
            session_id,
            user_id,
            status="failed",
            current_phase="timeout",
            progress_percent=100,
            extra={"error_message": err_text},
        )
        _update_db_session(
            session_factory,
            session_id,
            user_id,
            status="failed",
            current_phase="timeout",
            progress_percent=100,
            error_message=err_text,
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
        logger.exception(
            "Multi-agent analysis task failed for session=%s (retryable=%s)",
            session_id,
            is_retryable,
        )
        err_text = str(exc)
        _safe_redis_update(
            cache_store,
            session_id,
            user_id,
            status="failed",
            current_phase="error",
            progress_percent=100,
            extra={"error_message": err_text},
        )
        _update_db_session(
            session_factory,
            session_id,
            user_id,
            status="failed",
            current_phase="error",
            progress_percent=100,
            error_message=err_text,
        )
        if reraise_retryable and is_retryable:
            raise
        return {
            "session_id": session_id,
            "user_id": user_id,
            "status": "failed",
            "error": err_text,
            "retryable": is_retryable,
        }

    consensus = final_state.get("consensus_verdict")
    reasoning_graph = final_state.get("reasoning_graph")
    warnings_list = final_state.get("safety_warnings") or []

    results_kwargs: Dict[str, Any] = {}
    if isinstance(consensus, dict):
        results_kwargs["consensus_verdict"] = consensus
    if isinstance(reasoning_graph, dict):
        results_kwargs["reasoning_graph"] = reasoning_graph

    db_saved = _update_db_session(
        session_factory,
        session_id,
        user_id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        results_kwargs=results_kwargs or None,
    )
    if not db_saved:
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

    redis_ok = _safe_redis_update(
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
    ) and redis_ok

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
    return execute_multi_agent_analysis(
        session_id=session_id,
        user_id=user_id,
        state_payload=state_payload,
        include_consensus=include_consensus,
        reraise_retryable=True,
    )


def dispatch_multi_agent_analysis(
    session_id: str,
    user_id: str,
    state_payload: Dict[str, Any],
    *,
    include_consensus: bool = True,
    background_tasks: Optional[BackgroundTasks] = None,
    store: Optional[RedisSessionAndDebateStore] = None,
    session_factory: Callable[[], Session] = SessionLocal,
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
