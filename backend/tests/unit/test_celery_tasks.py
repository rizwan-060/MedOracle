"""Unit and failure-simulation tests for Step 15.2 Celery task queue & dispatcher."""

from __future__ import annotations

from typing import Any, Dict
from unittest.mock import MagicMock, patch

import pytest
from celery.exceptions import SoftTimeLimitExceeded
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
    ANALYSIS_TASK_NAME,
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


def test_celery_broker_resolution_and_production_safety() -> None:
    offline = Settings(
        app_env="development",
        redis_url=None,
        celery_broker_url=None,
        celery_result_backend=None,
    )
    assert resolve_broker_url(offline) == "memory://"
    assert resolve_result_backend(offline) == "cache+memory://"
    assert is_celery_broker_configured(offline) is False

    app_offline = create_celery_app(offline)
    assert app_offline.conf.task_always_eager is True
    assert app_offline.conf.task_serializer == "json"
    assert app_offline.conf.task_acks_late is True
    assert app_offline.conf.task_reject_on_worker_lost is True
    assert app_offline.conf.worker_prefetch_multiplier == 1

    # Invalid scheme rejected
    bad_scheme = Settings(celery_broker_url="http://invalid:6379/0")
    with pytest.raises(ValueError, match="Unsupported Celery broker URL scheme"):
        resolve_broker_url(bad_scheme)

    # Production refuses missing broker or eager mode
    prod_missing = Settings(
        app_env="production",
        redis_url=None,
        celery_broker_url=None,
        celery_result_backend=None,
    )
    with pytest.raises(RuntimeError, match="production"):
        create_celery_app(prod_missing)

    prod_eager = Settings(
        app_env="production",
        redis_url="redis://redis:6379/0",
        celery_task_always_eager=True,
    )
    with pytest.raises(RuntimeError, match="forbidden in production"):
        create_celery_app(prod_eager)

    online = Settings(
        app_env="production",
        redis_url="redis://redis:6379/0",
        celery_broker_url="redis://redis:6379/1",
        celery_result_backend="redis://redis:6379/2",
        celery_task_always_eager=False,
    )
    app_online = create_celery_app(online)
    assert app_online.conf.task_always_eager is False


def test_celery_task_registered_with_retry_policy() -> None:
    assert ANALYSIS_TASK_NAME in celery_app.tasks
    task = celery_app.tasks[ANALYSIS_TASK_NAME]
    assert task.max_retries == 2
    assert task.acks_late is True


def test_celery_health_check_distinguishes_broker_and_workers() -> None:
    # 1. In-memory fallback
    offline = Settings(app_env="development", redis_url=None, celery_broker_url=None)
    off_app = create_celery_app(offline)
    off_health = celery_health_check(app=off_app, settings=offline)
    assert off_health["status"] == "in_memory_fallback"
    assert off_health["healthy"] is False
    assert off_health["broker_connected"] is False
    assert off_health["workers_available"] is False

    # 2. Broker reachable AND worker responsive
    online = Settings(redis_url="redis://localhost:6379/0")
    mock_app = MagicMock()
    mock_app.conf.broker_url = "redis://localhost:6379/0"
    mock_app.conf.task_always_eager = False
    mock_conn = MagicMock()
    mock_app.connection_for_read.return_value.__enter__.return_value = mock_conn

    inspector = MagicMock()
    inspector.ping.return_value = {"celery@worker1": {"ok": "pong"}}
    inspector.registered.return_value = {"celery@worker1": [ANALYSIS_TASK_NAME]}
    inspector.active.return_value = {"celery@worker1": [{"id": "t1"}]}
    inspector.reserved.return_value = {"celery@worker1": []}
    mock_app.control.inspect.return_value = inspector

    ok_health = celery_health_check(app=mock_app, settings=online)
    assert ok_health["status"] == "healthy"
    assert ok_health["healthy"] is True
    assert ok_health["broker_connected"] is True
    assert ok_health["workers_available"] is True
    assert ok_health["worker_count"] == 1
    assert ok_health["registered_task_available"] is True
    assert ok_health["active_tasks"] == 1

    # 3. Broker reachable BUT no workers running
    inspector.ping.return_value = {}
    no_worker_health = celery_health_check(app=mock_app, settings=online)
    assert no_worker_health["status"] == "broker_connected_no_workers"
    assert no_worker_health["healthy"] is False
    assert no_worker_health["broker_connected"] is True
    assert no_worker_health["workers_available"] is False

    # 4. Worker inspection timeout
    inspector.ping.side_effect = TimeoutError("inspect timed out")
    timeout_health = celery_health_check(app=mock_app, settings=online)
    assert timeout_health["status"] == "broker_connected_no_workers"
    assert timeout_health["healthy"] is False
    assert "inspect_error" in timeout_health

    # 5. Broker unreachable
    mock_conn.ensure_connection.side_effect = ConnectionError("Redis down")
    bad_health = celery_health_check(app=mock_app, settings=online)
    assert bad_health["status"] == "broker_unreachable"
    assert bad_health["healthy"] is False
    assert bad_health["broker_connected"] is False


def test_execute_multi_agent_analysis_success_idempotency_and_terminal_protection() -> None:
    SessionFactory = _sqlite_session_factory()
    with SessionFactory() as db:
        db.add(User(id="user-1", email="u1@medoracle.ai", hashed_password="x", full_name="User One"))
        db.add(AnalysisSession(id="sess-1", user_id="user-1", status="pending", progress_percent=0))
        db.commit()

    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    mock_final_state: Dict[str, Any] = {
        "consensus_verdict": {"primary_risk": "cardiovascular", "confidence": 82.0},
        "reasoning_graph": {"nodes": [], "edges": []},
        "safety_warnings": [],
    }

    with patch("app.tasks.analysis_tasks.run_clinical_graph", return_value=mock_final_state) as mock_run:
        res1 = execute_multi_agent_analysis(
            session_id="sess-1",
            user_id="user-1",
            state_payload={"symptoms": ["chest_pain"]},
            include_consensus=True,
            store=store,
            session_factory=SessionFactory,
        )
        # Duplicate delivery must be skipped idempotently without re-running graph
        res2 = execute_multi_agent_analysis(
            session_id="sess-1",
            user_id="user-1",
            state_payload={"symptoms": ["chest_pain"]},
            include_consensus=True,
            store=store,
            session_factory=SessionFactory,
        )

    assert mock_run.call_count == 1
    assert res1["status"] == "completed"
    assert res1["redis_degraded"] is False
    assert res2["status"] == "completed"
    assert res2["skipped_duplicate"] is True


def test_tenant_ownership_mismatch_blocked() -> None:
    SessionFactory = _sqlite_session_factory()
    with SessionFactory() as db:
        db.add(User(id="alice", email="alice@medoracle.ai", hashed_password="x", full_name="Alice"))
        db.add(AnalysisSession(id="sess-alice", user_id="alice", status="pending", progress_percent=0))
        db.commit()

    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    with pytest.raises(PermissionError, match="does not own"):
        execute_multi_agent_analysis(
            session_id="sess-alice",
            user_id="bob",
            state_payload={},
            store=store,
            session_factory=SessionFactory,
        )

    with SessionFactory() as db:
        row = db.get(AnalysisSession, "sess-alice")
        assert row is not None
        assert row.status == "pending"


def test_failure_modes_db_redis_timeout_and_retryable_classification() -> None:
    SessionFactory = _sqlite_session_factory()
    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))

    # 1. SoftTimeLimitExceeded marks failed cleanly and does not reraise as retryable
    with patch(
        "app.tasks.analysis_tasks.run_clinical_graph",
        side_effect=SoftTimeLimitExceeded(),
    ):
        timeout_res = execute_multi_agent_analysis(
            session_id="sess-timeout",
            user_id="user-1",
            state_payload={},
            store=store,
            session_factory=SessionFactory,
            reraise_retryable=False,
        )
    assert timeout_res["status"] == "failed"
    assert timeout_res["retryable"] is False

    # 2. Retryable ConnectionError reraises when reraise_retryable=True
    with patch(
        "app.tasks.analysis_tasks.run_clinical_graph",
        side_effect=ConnectionError("Ollama unreachable"),
    ):
        with pytest.raises(ConnectionError):
            execute_multi_agent_analysis(
                session_id="sess-conn",
                user_id="user-1",
                state_payload={},
                store=store,
                session_factory=SessionFactory,
                reraise_retryable=True,
            )

    # 3. Permanent ValueError is NOT reraised even when reraise_retryable=True
    with patch(
        "app.tasks.analysis_tasks.run_clinical_graph",
        side_effect=ValueError("Invalid clinical state"),
    ):
        perm_res = execute_multi_agent_analysis(
            session_id="sess-perm",
            user_id="user-1",
            state_payload={},
            store=store,
            session_factory=SessionFactory,
            reraise_retryable=True,
        )
    assert perm_res["status"] == "failed"
    assert perm_res["retryable"] is False

    # 4. Redis failure degrades gracefully when DB succeeds
    failing_store = MagicMock(spec=RedisSessionAndDebateStore)
    failing_store.get_session_state.return_value = None
    failing_store.set_session_state.side_effect = RuntimeError("Redis connection lost")
    failing_store.update_session_progress.side_effect = RuntimeError("Redis connection lost")
    with patch(
        "app.tasks.analysis_tasks.run_clinical_graph",
        return_value={"consensus_verdict": {"ok": True}, "safety_warnings": []},
    ):
        degraded_res = execute_multi_agent_analysis(
            session_id="sess-redis-down",
            user_id="user-1",
            state_payload={},
            store=failing_store,
            session_factory=SessionFactory,
        )
    assert degraded_res["status"] == "completed"
    assert degraded_res["redis_degraded"] is True

    # 5. DB persistence failure after graph execution fails closed (never reports completed)
    with SessionFactory() as db:
        db.add(User(id="user-2", email="u2@medoracle.ai", hashed_password="x", full_name="User Two"))
        db.add(AnalysisSession(id="sess-dbfail", user_id="user-2", status="pending", progress_percent=0))
        db.commit()

    with (
        patch(
            "app.tasks.analysis_tasks.run_clinical_graph",
            return_value={"consensus_verdict": {"ok": True}},
        ),
        patch(
            "app.tasks.analysis_tasks._finalize_db_execution",
            return_value="db_error",
        ),
    ):
        db_fail_res = execute_multi_agent_analysis(
            session_id="sess-dbfail",
            user_id="user-2",
            state_payload={},
            store=store,
            session_factory=SessionFactory,
        )
    assert db_fail_res["status"] == "failed"
    assert "Database persistence failed" in db_fail_res["error"]


def test_dispatch_routing_and_delay_failure_fallback() -> None:
    # 1. Healthy Celery broker & workers -> .delay(...)
    mock_async = MagicMock()
    mock_async.id = "celery-task-123"
    with (
        patch("app.tasks.analysis_tasks.is_celery_broker_configured", return_value=True),
        patch(
            "app.tasks.analysis_tasks.celery_health_check",
            return_value={"broker_connected": True, "workers_available": True},
        ),
        patch.object(run_multi_agent_analysis_task, "delay", return_value=mock_async),
    ):
        res = dispatch_multi_agent_analysis("sess-c", "user-1", {"a": 1})
    assert res["dispatch_mode"] == "celery"
    assert res["distributed_worker"] is True
    assert res["task_id"] == "celery-task-123"

    # 2. Celery .delay() raises -> graceful BackgroundTasks fallback
    bg = BackgroundTasks()
    with (
        patch("app.tasks.analysis_tasks.is_celery_broker_configured", return_value=True),
        patch(
            "app.tasks.analysis_tasks.celery_health_check",
            return_value={"broker_connected": True, "workers_available": True},
        ),
        patch.object(run_multi_agent_analysis_task, "delay", side_effect=ConnectionError("Broker lost")),
    ):
        res_bg = dispatch_multi_agent_analysis("sess-bg", "user-1", {}, background_tasks=bg)
    assert res_bg["dispatch_mode"] == "fastapi_background_tasks"
    assert res_bg["distributed_worker"] is False
    assert len(bg.tasks) == 1

    # 3. Offline inline fallback
    SessionFactory = _sqlite_session_factory()
    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    with (
        patch("app.tasks.analysis_tasks.is_celery_broker_configured", return_value=False),
        patch(
            "app.tasks.analysis_tasks.run_clinical_graph",
            return_value={"consensus_verdict": {"ok": True}},
        ),
    ):
        res_inline = dispatch_multi_agent_analysis(
            "sess-in",
            "user-1",
            {},
            store=store,
            session_factory=SessionFactory,
        )
    assert res_inline["dispatch_mode"] == "inline_fallback"
    assert res_inline["distributed_worker"] is False
    assert res_inline["status"] == "completed"


def test_concurrent_duplicate_delivery_only_one_claims(tmp_path) -> None:
    """Two threads racing with independent DB transactions: only one may execute."""
    import threading
    import time

    db_file = tmp_path / "concurrent_claim.db"
    engine = create_engine(
        f"sqlite:///{db_file}",
        connect_args={"check_same_thread": False, "timeout": 30},
    )
    Base.metadata.create_all(bind=engine)
    SessionFactory = sessionmaker(
        autocommit=False, autoflush=False, bind=engine, expire_on_commit=False
    )

    with SessionFactory() as db:
        db.add(User(id="u-race", email="race@medoracle.ai", hashed_password="x", full_name="Race"))
        db.add(AnalysisSession(id="sess-race", user_id="u-race", status="pending", progress_percent=0))
        db.commit()

    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    barrier = threading.Barrier(2)
    exec_count = 0
    exec_lock = threading.Lock()
    results: list[Dict[str, Any]] = []

    def _slow_graph(*args: Any, **kwargs: Any) -> Dict[str, Any]:
        nonlocal exec_count
        with exec_lock:
            exec_count += 1
        time.sleep(0.15)
        return {"consensus_verdict": {"winner": "single"}, "safety_warnings": []}

    def _worker() -> None:
        barrier.wait()
        res = execute_multi_agent_analysis(
            session_id="sess-race",
            user_id="u-race",
            state_payload={},
            store=store,
            session_factory=SessionFactory,
        )
        results.append(res)

    with patch("app.tasks.analysis_tasks.run_clinical_graph", side_effect=_slow_graph):
        t1 = threading.Thread(target=_worker)
        t2 = threading.Thread(target=_worker)
        t1.start()
        t2.start()
        t1.join(timeout=10)
        t2.join(timeout=10)

    assert exec_count == 1
    statuses = sorted(r["status"] for r in results)
    assert statuses == ["completed", "running"]
    dup = next(r for r in results if r["status"] == "running")
    assert dup["skipped_duplicate"] is True
    assert dup["in_progress"] is True


def test_expired_lease_recovery_and_stale_worker_fencing() -> None:
    """Expired lease can be reclaimed; slow original worker is fenced out on write."""
    from datetime import datetime, timedelta, timezone
    from app.tasks.analysis_tasks import _claim_db_execution, _finalize_db_execution

    SessionFactory = _sqlite_session_factory()
    with SessionFactory() as db:
        db.add(User(id="u-lease", email="lease@medoracle.ai", hashed_password="x", full_name="Lease"))
        db.add(AnalysisSession(id="sess-lease", user_id="u-lease", status="pending", progress_percent=0))
        db.commit()

    # Worker A claims session
    status_a, _ = _claim_db_execution(SessionFactory, "sess-lease", "u-lease", "tokenA", lease_seconds=60)
    assert status_a == "claimed"

    # Simulate Worker A stalling past lease expiry (bypass ORM onupdate)
    from sqlalchemy import update as sa_update
    with SessionFactory() as db:
        db.execute(
            sa_update(AnalysisSession)
            .where(AnalysisSession.id == "sess-lease")
            .values(updated_at=datetime.now(timezone.utc) - timedelta(seconds=120))
        )
        db.commit()

    # Worker B reclaims expired lease and completes
    status_b, _ = _claim_db_execution(SessionFactory, "sess-lease", "u-lease", "tokenB", lease_seconds=60)
    assert status_b == "claimed"
    fin_b = _finalize_db_execution(
        SessionFactory,
        "sess-lease",
        "u-lease",
        "tokenB",
        status="completed",
        current_phase="completed",
        progress_percent=100,
        consensus_verdict={"authoritative": "workerB"},
    )
    assert fin_b == "updated"

    # Old Worker A wakes up and tries to overwrite with stale tokenA -> fenced out
    fin_a = _finalize_db_execution(
        SessionFactory,
        "sess-lease",
        "u-lease",
        "tokenA",
        status="failed",
        current_phase="error",
        progress_percent=100,
        error_message="stale error",
    )
    assert fin_a == "stale_claim"

    with SessionFactory() as db:
        final_row = db.get(AnalysisSession, "sess-lease")
        assert final_row is not None
        assert final_row.status == "completed"
        assert final_row.consensus_verdict == {"authoritative": "workerB"}


def test_retry_lifecycle_retrying_then_success_and_exhaustion() -> None:
    SessionFactory = _sqlite_session_factory()
    with SessionFactory() as db:
        db.add(User(id="u-ret", email="ret@medoracle.ai", hashed_password="x", full_name="Retry"))
        db.add(AnalysisSession(id="sess-ret", user_id="u-ret", status="pending", progress_percent=0))
        db.commit()

    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))

    # 1. First retryable failure with can_retry=True -> status='retrying', reraises
    with patch("app.tasks.analysis_tasks.run_clinical_graph", side_effect=ConnectionError("transient")):
        with pytest.raises(ConnectionError):
            execute_multi_agent_analysis(
                session_id="sess-ret",
                user_id="u-ret",
                state_payload={},
                store=store,
                session_factory=SessionFactory,
                reraise_retryable=True,
                can_retry=True,
            )

    with SessionFactory() as db:
        row = db.get(AnalysisSession, "sess-ret")
        assert row is not None
        assert row.status == "retrying"

    # 2. Retry succeeds -> status='completed'
    with patch(
        "app.tasks.analysis_tasks.run_clinical_graph",
        return_value={"consensus_verdict": {"recovered": True}, "safety_warnings": []},
    ):
        ok_res = execute_multi_agent_analysis(
            session_id="sess-ret",
            user_id="u-ret",
            state_payload={},
            store=store,
            session_factory=SessionFactory,
            reraise_retryable=True,
            can_retry=False,
        )
    assert ok_res["status"] == "completed"

    # 3. Exhausted retries on a fresh session -> status='failed'
    with SessionFactory() as db:
        db.add(AnalysisSession(id="sess-exh", user_id="u-ret", status="pending", progress_percent=0))
        db.commit()

    with patch("app.tasks.analysis_tasks.run_clinical_graph", side_effect=TimeoutError("still down")):
        with pytest.raises(TimeoutError):
            execute_multi_agent_analysis(
                session_id="sess-exh",
                user_id="u-ret",
                state_payload={},
                store=store,
                session_factory=SessionFactory,
                reraise_retryable=True,
                can_retry=False,
            )

    with SessionFactory() as db:
        exh_row = db.get(AnalysisSession, "sess-exh")
        assert exh_row is not None
        assert exh_row.status == "failed"


def test_completed_db_reconciles_stale_redis_and_celery_apply_eager() -> None:
    """Authoritative completed DB repairs stale Redis; Celery .apply() runs on Python 3.14."""
    SessionFactory = _sqlite_session_factory()
    with SessionFactory() as db:
        db.add(User(id="u-rec", email="rec@medoracle.ai", hashed_password="x", full_name="Reconcile"))
        db.add(
            AnalysisSession(
                id="sess-rec",
                user_id="u-rec",
                status="completed",
                current_phase="completed",
                progress_percent=100,
                consensus_verdict={"done": True},
            )
        )
        db.commit()

    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    store.set_session_state("sess-rec", "u-rec", {"status": "running", "progress_percent": 10})

    res = execute_multi_agent_analysis(
        session_id="sess-rec",
        user_id="u-rec",
        state_payload={},
        store=store,
        session_factory=SessionFactory,
    )
    assert res["status"] == "completed"
    assert res["skipped_duplicate"] is True

    repaired = store.get_session_state("sess-rec", "u-rec")
    assert repaired is not None
    assert repaired["status"] == "completed"
    assert repaired["reconciled_from_db"] is True

    # Verify real Celery task serialization & eager execution on Python 3.14 / Celery 5.7.0
    with (
        patch("app.tasks.analysis_tasks.SessionLocal", SessionFactory),
        patch(
            "app.tasks.analysis_tasks.run_clinical_graph",
            return_value={"consensus_verdict": {"via": "celery_apply"}, "safety_warnings": []},
        ),
    ):
        eager_result = run_multi_agent_analysis_task.apply(
            args=("sess-eager-1", "u-rec", {"symptoms": ["fatigue"]}, True)
        ).get()
    assert eager_result["status"] == "completed"
    assert eager_result["consensus_reached"] is True

