"""Celery application configuration and broker diagnostics (Step 15.2)."""

from __future__ import annotations

import logging
from typing import Any, Dict, Optional

from celery import Celery

from app.core.config import Settings, get_settings

logger = logging.getLogger("medoracle.tasks.celery")


def resolve_broker_url(settings: Optional[Settings] = None) -> str:
    """Resolve Celery broker URL, falling back to in-memory transport offline."""
    cfg = settings or get_settings()
    if cfg.celery_broker_url:
        return cfg.celery_broker_url
    if cfg.redis_url:
        return cfg.redis_url
    return "memory://"


def resolve_result_backend(settings: Optional[Settings] = None) -> str:
    """Resolve Celery result backend, falling back to in-memory cache offline."""
    cfg = settings or get_settings()
    if cfg.celery_result_backend:
        return cfg.celery_result_backend
    if cfg.redis_url:
        return cfg.redis_url
    return "cache+memory://"


def is_celery_broker_configured(settings: Optional[Settings] = None) -> bool:
    """Return True when a real external broker (e.g. Redis) is configured."""
    broker = resolve_broker_url(settings)
    return not broker.startswith("memory://")


def create_celery_app(settings: Optional[Settings] = None) -> Celery:
    """Construct and configure the MedOracle Celery application instance."""
    cfg = settings or get_settings()
    broker_url = resolve_broker_url(cfg)
    result_backend = resolve_result_backend(cfg)

    app = Celery(
        "medoracle",
        broker=broker_url,
        backend=result_backend,
        include=["app.tasks.analysis_tasks"],
    )

    eager = cfg.celery_task_always_eager or broker_url.startswith("memory://")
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
        broker_connection_retry_on_startup=True,
        result_expires=3600,
    )
    return app


celery_app = create_celery_app()


def celery_health_check(
    app: Optional[Celery] = None,
    settings: Optional[Settings] = None,
) -> Dict[str, Any]:
    """Inspect Celery broker configuration and live Redis/broker reachability."""
    cfg = settings or get_settings()
    target_app = app or celery_app
    broker_url = str(target_app.conf.broker_url or resolve_broker_url(cfg))

    if broker_url.startswith("memory://"):
        return {
            "status": "in_memory_fallback",
            "healthy": False,
            "broker_configured": False,
            "task_always_eager": bool(target_app.conf.task_always_eager),
        }

    try:
        with target_app.connection_for_read() as conn:
            conn.ensure_connection(max_retries=1, interval_start=0, interval_step=0)
        return {
            "status": "broker_connected",
            "healthy": True,
            "broker_configured": True,
            "task_always_eager": bool(target_app.conf.task_always_eager),
        }
    except Exception as exc:
        logger.warning("Celery broker health check failed: %s", exc)
        return {
            "status": "broker_unreachable",
            "healthy": False,
            "broker_configured": True,
            "task_always_eager": bool(target_app.conf.task_always_eager),
            "error": str(exc),
        }

