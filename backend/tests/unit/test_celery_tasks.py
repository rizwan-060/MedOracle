"""Unit tests for Step 15.2 Celery task queue & dispatcher."""

from __future__ import annotations

from typing import Any, Dict
from unittest.mock import MagicMock, patch

from fastapi import BackgroundTasks
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.core.cache import CacheManager, InMemoryCacheBackend
from app.core.config import Settings
from app.core.redis import RedisSessionAndDebateStore
from app.database.models import AnalysisSession, Base, User
from app.tasks.analysis_tasks import (
    dispatch_multi_agent_analysis,
    execute_multi_agent_analysis,
    run_multi_agent_analysis_task,
)
from app.tasks.celery_app import (
    celery_app,
    celery_health_check,
    create_celery_app,
    is_celery_broker_configured,
    resolve_broker_url,
    resolve_result_backend,
)


def _sqlite_session_factory():
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
    Base.metadata.create_all(bind=engine)
    return sessionmaker(autocommit=False, autoflush=False, bind=engine, expire_on_commit=False)


def test_celery_broker_resolution_and_offline_config() -> None:
    offline = Settings(redis_url=None, celery_broker_url=None, celery_result_backend=None)
    assert resolve_broker_url(offline) == "memory://"
    assert resolve_result_backend(offline) == "cache+memory://"
    assert is_celery_broker_configured(offline) is False

    app_offline = create_celery_app(offline)
    assert app_offline.conf.task_always_eager is True
    assert app_offline.conf.task_serializer == "json"
    assert app_offline.conf.task_acks_late is True
    assert app_offline.conf.task_reject_on_worker_lost is True

    online = Settings(
        redis_url="redis://localhost:6379/0",
        celery_broker_url="redis://localhost:6379/1",
        celery_result_backend="redis://localhost:6379/2",
        celery_task_always_eager=False,
    )
    assert resolve_broker_url(online) == "redis://localhost:6379/1"
    assert resolve_result_backend(online) == "redis://localhost:6379/2"
    assert is_celery_broker_configured(online) is True

    app_online = create_celery_app(online)
    assert app_online.conf.task_always_eager is False


def test_celery_task_registered() -> None:
    assert "medoracle.analysis.run_multi_agent_analysis" in celery_app.tasks


def test_celery_health_check_states() -> None:
    offline = Settings(redis_url=None, celery_broker_url=None)
    off_app = create_celery_app(offline)
    off_health = celery_health_check(app=off_app, settings=offline)
    assert off_health["status"] == "in_memory_fallback"
    assert off_health["healthy"] is False
    assert off_health["broker_configured"] is False

    online = Settings(redis_url="redis://localhost:6379/0")
    mock_app = MagicMock()
    mock_app.conf.broker_url = "redis://localhost:6379/0"
    mock_app.conf.task_always_eager = False
    mock_conn = MagicMock()
    mock_app.connection_for_read.return_value.__enter__.return_value = mock_conn

    ok_health = celery_health_check(app=mock_app, settings=online)
    assert ok_health["status"] == "broker_connected"
    assert ok_health["healthy"] is True

    mock_conn.ensure_connection.side_effect = ConnectionError("Redis down")
    bad_health = celery_health_check(app=mock_app, settings=online)
    assert bad_health["status"] == "broker_unreachable"
    assert bad_health["healthy"] is False


def test_execute_multi_agent_analysis_success_updates_store_and_db() -> None:
    SessionFactory = _sqlite_session_factory()
    with SessionFactory() as db:
        user = User(id="user-1", email="u1@medoracle.ai", hashed_password="x", full_name="Test User")
        db.add(user)
        db.add(AnalysisSession(id="sess-1", user_id="user-1", status="pending", progress_percent=0))
        db.commit()

    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    mock_final_state: Dict[str, Any] = {
        "consensus_verdict": {"primary_risk": "cardiovascular", "confidence": 82.0},
        "reasoning_graph": {"nodes": [], "edges": []},
        "safety_warnings": [],
    }

    with patch("app.tasks.analysis_tasks.run_clinical_graph", return_value=mock_final_state) as mock_run:
        result = execute_multi_agent_analysis(
            session_id="sess-1",
            user_id="user-1",
            state_payload={"symptoms": ["chest_pain"]},
            include_consensus=True,
            store=store,
            session_factory=SessionFactory,
        )

    mock_run.assert_called_once()
    assert result["status"] == "completed"
    assert result["consensus_reached"] is True

    cached = store.get_session_state("sess-1", "user-1")
    assert cached is not None
    assert cached["status"] == "completed"
    assert cached["progress_percent"] == 100

    with SessionFactory() as db:
        row = db.get(AnalysisSession, "sess-1")
        assert row is not None
        assert row.status == "completed"
        assert row.progress_percent == 100
        assert row.consensus_verdict == {"primary_risk": "cardiovascular", "confidence": 82.0}


def test_execute_multi_agent_analysis_failure_marks_failed() -> None:
    SessionFactory = _sqlite_session_factory()
    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))

    with patch("app.tasks.analysis_tasks.run_clinical_graph", side_effect=RuntimeError("LLM timeout")):
        result = execute_multi_agent_analysis(
            session_id="sess-err",
            user_id="user-1",
            state_payload={},
            store=store,
            session_factory=SessionFactory,
        )

    assert result["status"] == "failed"
    assert "LLM timeout" in result["error"]
    cached = store.get_session_state("sess-err", "user-1")
    assert cached is not None
    assert cached["status"] == "failed"


def test_dispatch_routes_to_celery_when_healthy_and_falls_back_offline() -> None:
    # 1. Healthy Celery broker -> .delay(...)
    mock_async = MagicMock()
    mock_async.id = "celery-task-123"
    with (
        patch("app.tasks.analysis_tasks.is_celery_broker_configured", return_value=True),
        patch("app.tasks.analysis_tasks.celery_health_check", return_value={"healthy": True}),
        patch.object(run_multi_agent_analysis_task, "delay", return_value=mock_async) as mock_delay,
    ):
        res = dispatch_multi_agent_analysis("sess-c", "user-1", {"a": 1})
    assert res["dispatch_mode"] == "celery"
    assert res["task_id"] == "celery-task-123"
    assert res["status"] == "queued"
    mock_delay.assert_called_once()

    # 2. Offline broker with BackgroundTasks -> fastapi_background_tasks
    bg = BackgroundTasks()
    with patch("app.tasks.analysis_tasks.is_celery_broker_configured", return_value=False):
        res_bg = dispatch_multi_agent_analysis("sess-bg", "user-1", {}, background_tasks=bg)
    assert res_bg["dispatch_mode"] == "fastapi_background_tasks"
    assert len(bg.tasks) == 1

    # 3. Offline broker without BackgroundTasks -> inline_fallback
    with (
        patch("app.tasks.analysis_tasks.is_celery_broker_configured", return_value=False),
        patch("app.tasks.analysis_tasks.run_clinical_graph", return_value={"consensus_verdict": {"ok": True}}),
    ):
        res_inline = dispatch_multi_agent_analysis("sess-in", "user-1", {})
    assert res_inline["dispatch_mode"] == "inline_fallback"
    assert res_inline["status"] == "completed"

