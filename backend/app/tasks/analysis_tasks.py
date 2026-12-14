"""Celery task definitions and dispatcher for multi-agent clinical analyses (Step 15.2)."""

from __future__ import annotations

import logging
from typing import Any, Callable, Dict, Optional

from fastapi import BackgroundTasks
from sqlalchemy.orm import Session

from app.core.redis import RedisSessionAndDebateStore
from app.database.repositories import AnalysisSessionRepository
from app.database.session import SessionLocal
from app.graph.workflow import run_clinical_graph
from app.tasks.celery_app import celery_app, celery_health_check, is_celery_broker_configured

logger = logging.getLogger("medoracle.tasks.analysis")


def _build_store() -> RedisSessionAndDebateStore:
    return RedisSessionAndDebateStore()


def _update_db_session(
    session_factory: Callable[[], Session],
    session_id: str,
    *,
    status: str,
    current_phase: str,
    progress_percent: int,
    error_message: Optional[str] = None,
    results_kwargs: Optional[Dict[str, Any]] = None,
) -> None:
    """Safely update AnalysisSession status/results when a DB record exists."""
    db: Optional[Session] = None
    try:
        db = session_factory()
        repo = AnalysisSessionRepository(db)
        repo.update_status(
            session_id=session_id,
            status=status,
            current_phase=current_phase,
            progress_percent=progress_percent,
            error_message=error_message,
        )
        if results_kwargs:
            repo.update_results(session_id, **results_kwargs)
    except Exception as exc:
        logger.warning(
            "Unable to persist DB status update for session=%s: %s",
            session_id,
            exc,
        )
    finally:
        if db is not None:
            db.close()


def execute_multi_agent_analysis(
    session_id: str,
    user_id: str,
    state_payload: Dict[str, Any],
    *,
    include_consensus: bool = True,
    store: Optional[RedisSessionAndDebateStore] = None,
    session_factory: Callable[[], Session] = SessionLocal,
) -> Dict[str, Any]:
    """Run LangGraph multi-agent clinical pipeline and persist progress/results."""
    if not session_id or not user_id:
        raise ValueError("session_id and user_id are required")

    cache_store = store or _build_store()
    graph_state: Dict[str, Any] = {
        **state_payload,
        "session_id": session_id,
        "user_id": user_id,
    }

    cache_store.set_session_state(
        session_id,
        user_id,
        {
            "status": "running",
            "current_phase": "langgraph_orchestration",
            "progress_percent": 10,
        },
    )
    _update_db_session(
        session_factory,
        session_id,
        status="running",
        current_phase="langgraph_orchestration",
        progress_percent=10,
    )

    try:
        final_state = run_clinical_graph(
            graph_state,  # type: ignore[arg-type]
            include_consensus=include_consensus,
        )
    except Exception as exc:
        logger.exception("Multi-agent analysis task failed for session=%s", session_id)
        err_text = str(exc)
        cache_store.update_session_progress(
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
            status="failed",
            current_phase="error",
            progress_percent=100,
            error_message=err_text,
        )
        return {
            "session_id": session_id,
            "user_id": user_id,
            "status": "failed",
            "error": err_text,
        }

    consensus = final_state.get("consensus_verdict")
    reasoning_graph = final_state.get("reasoning_graph")
    warnings_list = final_state.get("safety_warnings") or []

    cache_store.update_session_progress(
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

    results_kwargs: Dict[str, Any] = {}
    if isinstance(consensus, dict):
        results_kwargs["consensus_verdict"] = consensus
    if isinstance(reasoning_graph, dict):
        results_kwargs["reasoning_graph"] = reasoning_graph

    _update_db_session(
        session_factory,
        session_id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        results_kwargs=results_kwargs or None,
    )

    return {
        "session_id": session_id,
        "user_id": user_id,
        "status": "completed",
        "consensus_reached": bool(consensus),
        "has_safety_warnings": bool(warnings_list),
    }


@celery_app.task(
    name="medoracle.analysis.run_multi_agent_analysis",
    bind=True,
    max_retries=2,
    default_retry_delay=5,
)
def run_multi_agent_analysis_task(
    self: Any,
    session_id: str,
    user_id: str,
    state_payload: Dict[str, Any],
    include_consensus: bool = True,
) -> Dict[str, Any]:
    """Celery task entrypoint for asynchronous LangGraph multi-agent analysis."""
    return execute_multi_agent_analysis(
        session_id=session_id,
        user_id=user_id,
        state_payload=state_payload,
        include_consensus=include_consensus,
    )


def dispatch_multi_agent_analysis(
    session_id: str,
    user_id: str,
    state_payload: Dict[str, Any],
    *,
    include_consensus: bool = True,
    background_tasks: Optional[BackgroundTasks] = None,
) -> Dict[str, Any]:
    """Dispatch multi-agent analysis via Celery/Redis or fall back locally."""
    if not session_id or not user_id:
        raise ValueError("session_id and user_id are required")

    if is_celery_broker_configured():
        health = celery_health_check()
        if health.get("healthy"):
            async_result = run_multi_agent_analysis_task.delay(
                session_id,
                user_id,
                state_payload,
                include_consensus,
            )
            return {
                "dispatch_mode": "celery",
                "task_id": str(async_result.id),
                "session_id": session_id,
                "status": "queued",
            }

    if background_tasks is not None:
        background_tasks.add_task(
            execute_multi_agent_analysis,
            session_id,
            user_id,
            state_payload,
            include_consensus=include_consensus,
        )
        return {
            "dispatch_mode": "fastapi_background_tasks",
            "task_id": None,
            "session_id": session_id,
            "status": "queued",
        }

    result = execute_multi_agent_analysis(
        session_id=session_id,
        user_id=user_id,
        state_payload=state_payload,
        include_consensus=include_consensus,
    )
    return {
        "dispatch_mode": "inline_fallback",
        "task_id": None,
        "session_id": session_id,
        "status": result.get("status", "completed"),
        "result": result,
    }

