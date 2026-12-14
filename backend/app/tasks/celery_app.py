"""Celery application configuration and worker/broker diagnostics (Step 15.2)."""

from __future__ import annotations

import logging
from typing import Any, Dict, List, Optional

from celery import Celery

from app.core.config import Settings, get_settings

logger = logging.getLogger("medoracle.tasks.celery")

ANALYSIS_TASK_NAME = "medoracle.analysis.run_multi_agent_analysis"
_ALLOWED_BROKER_SCHEMES = ("redis://", "rediss://", "memory://", "amqp://", "amqps://")


def resolve_broker_url(settings: Optional[Settings] = None) -> str:
    """Resolve Celery broker URL, failing safely in production if unconfigured."""
    cfg = settings or get_settings()
    broker = cfg.celery_broker_url or cfg.redis_url
    if not broker:
        if cfg.app_env.lower() == "production":
            raise RuntimeError(
                "Celery broker URL (CELERY_BROKER_URL or REDIS_URL) must be configured in production."
            )
        return "memory://"

    if not broker.startswith(_ALLOWED_BROKER_SCHEMES):
        raise ValueError(f"Unsupported Celery broker URL scheme: {broker}")
    return broker


def resolve_result_backend(settings: Optional[Settings] = None) -> str:
    """Resolve Celery result backend, falling back to in-memory cache offline."""
    cfg = settings or get_settings()
    backend = cfg.celery_result_backend or cfg.redis_url
    if not backend:
        if cfg.app_env.lower() == "production":
            raise RuntimeError(
                "Celery result backend (CELERY_RESULT_BACKEND or REDIS_URL) must be configured in production."
            )
        return "cache+memory://"
    return backend


def is_celery_broker_configured(settings: Optional[Settings] = None) -> bool:
    """Return True when a real external broker (e.g. Redis) is configured."""
    try:
        broker = resolve_broker_url(settings)
    except (RuntimeError, ValueError):
        return False
    return not broker.startswith("memory://")


def create_celery_app(settings: Optional[Settings] = None) -> Celery:
    """Construct and configure the MedOracle Celery application instance."""
    cfg = settings or get_settings()
    broker_url = resolve_broker_url(cfg)
    result_backend = resolve_result_backend(cfg)

    is_prod = cfg.app_env.lower() == "production"
    if is_prod and cfg.celery_task_always_eager:
        raise RuntimeError(
            "CELERY_TASK_ALWAYS_EAGER=true is forbidden in production."
        )

    eager = bool(cfg.celery_task_always_eager or broker_url.startswith("memory://"))

    app = Celery(
        "medoracle",
        broker=broker_url,
        backend=result_backend,
        include=["app.tasks.analysis_tasks"],
    )

    app.conf.update(
        task_serializer="json",
        accept_content=["json"],
        result_serializer="json",
        timezone="UTC",
        enable_utc=True,
        task_acks_late=True,
        task_reject_on_worker_lost=True,
        worker_prefetch_multiplier=1,
        task_soft_time_limit=cfg.celery_task_soft_time_limit,
        task_time_limit=cfg.celery_task_time_limit,
        task_always_eager=eager,
        task_eager_propagates=eager,
        broker_connection_retry_on_startup=False,
        broker_connection_max_retries=2,
        broker_transport_options={
            "socket_connect_timeout": 2,
            "socket_timeout": 3,
            "visibility_timeout": 3600,
        },
        redis_socket_connect_timeout=2.0,
        redis_socket_timeout=3.0,
        result_expires=3600,
    )
    return app


celery_app = create_celery_app()


def celery_health_check(
    app: Optional[Celery] = None,
    settings: Optional[Settings] = None,
    inspect_timeout: float = 1.5,
) -> Dict[str, Any]:
    """Read-only diagnostic distinguishing broker reachability and worker responsiveness."""
    cfg = settings or get_settings()
    target_app = app or celery_app

    try:
        broker_url = str(target_app.conf.broker_url or resolve_broker_url(cfg))
    except (RuntimeError, ValueError) as exc:
        return {
            "status": "configuration_error",
            "healthy": False,
            "broker_configured": False,
            "broker_connected": False,
            "workers_available": False,
            "worker_count": 0,
            "registered_task_available": False,
            "task_always_eager": False,
            "error": str(exc),
        }

    if broker_url.startswith("memory://"):
        return {
            "status": "in_memory_fallback",
            "healthy": False,
            "broker_configured": False,
            "broker_connected": False,
            "workers_available": False,
            "worker_count": 0,
            "registered_task_available": False,
            "task_always_eager": bool(target_app.conf.task_always_eager),
        }

    try:
        with target_app.connection_for_read() as conn:
            conn.ensure_connection(max_retries=1, interval_start=0, interval_step=0)
    except Exception as exc:
        logger.warning("Celery broker health check failed: %s", exc)
        return {
            "status": "broker_unreachable",
            "healthy": False,
            "broker_configured": True,
            "broker_connected": False,
            "workers_available": False,
            "worker_count": 0,
            "registered_task_available": False,
            "task_always_eager": bool(target_app.conf.task_always_eager),
            "error": str(exc),
        }

    # Broker is reachable; now inspect live Celery workers with a bounded timeout.
    worker_names: List[str] = []
    registered_available = False
    active_count = 0
    reserved_count = 0
    inspect_error: Optional[str] = None

    try:
        inspector = target_app.control.inspect(timeout=inspect_timeout)
        ping_res = inspector.ping() or {}
        if isinstance(ping_res, dict):
            worker_names = sorted(ping_res.keys())

        if worker_names:
            reg_res = inspector.registered() or {}
            if isinstance(reg_res, dict):
                registered_available = any(
                    isinstance(tasks, list) and ANALYSIS_TASK_NAME in tasks
                    for tasks in reg_res.values()
                )
            active_res = inspector.active() or {}
            if isinstance(active_res, dict):
                active_count = sum(
                    len(v) for v in active_res.values() if isinstance(v, list)
                )
            reserved_res = inspector.reserved() or {}
            if isinstance(reserved_res, dict):
                reserved_count = sum(
                    len(v) for v in reserved_res.values() if isinstance(v, list)
                )
    except Exception as exc:
        inspect_error = str(exc)
        logger.warning("Celery worker inspection timed out or failed: %s", exc)

    workers_available = len(worker_names) > 0
    status = "healthy" if workers_available else "broker_connected_no_workers"

    result: Dict[str, Any] = {
        "status": status,
        "healthy": workers_available,
        "broker_configured": True,
        "broker_connected": True,
        "workers_available": workers_available,
        "worker_count": len(worker_names),
        "workers": worker_names,
        "registered_task_available": registered_available,
        "active_tasks": active_count,
        "reserved_tasks": reserved_count,
        "task_always_eager": bool(target_app.conf.task_always_eager),
    }
    if inspect_error:
        result["inspect_error"] = inspect_error
    return result
