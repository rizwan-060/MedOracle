"""Unit & mocked-Redis tests for Step 15.1 RedisSessionAndDebateStore.

Note: Local Windows environment has no Redis server installed; real Redis
integration is not claimed here. Tests cover InMemory fallback, concurrency,
error resilience, and mocked RedisCacheBackend Lua/CAS paths.
"""

from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
import time
from unittest.mock import MagicMock

import pytest

from app.core.cache import CacheManager, InMemoryCacheBackend, RedisCacheBackend
from app.core.config import get_settings
from app.core.redis import RATE_LIMIT_LUA, RedisSessionAndDebateStore


@pytest.fixture
def store():
    CacheManager.reset_instance()
    cm = CacheManager(backend=InMemoryCacheBackend())
    return RedisSessionAndDebateStore(cache_manager=cm)


def test_session_state_lifecycle_ttl_and_tenant_isolation(store):
    assert store.set_session_state(
        "sess-1",
        "user-a",
        {"status": "running", "current_phase": "symptom_analysis", "progress_percent": 25},
        ttl=1,
    )

    own = store.get_session_state("sess-1", "user-a")
    assert own is not None
    assert own["status"] == "running"
    assert own["progress_percent"] == 25

    # Cross-tenant read, progress update, & delete must be blocked
    assert store.get_session_state("sess-1", "user-b") is None
    assert store.update_session_progress("sess-1", "user-b", progress_percent=90) is None
    assert store.delete_session_state("sess-1", "user-b") is False

    # Update progress (clamps >100 to 100, prevents user_id/session_id override)
    updated = store.update_session_progress(
        "sess-1",
        "user-a",
        status="completed",
        current_phase="consensus",
        progress_percent=150,
        extra={"user_id": "hijack", "session_id": "hijack", "urgency_level": "moderate"},
        ttl=1,
    )
    assert updated is not None
    assert updated["user_id"] == "user-a"
    assert updated["session_id"] == "sess-1"
    assert updated["progress_percent"] == 100
    assert updated["urgency_level"] == "moderate"

    # TTL expiration
    time.sleep(1.1)
    assert store.get_session_state("sess-1", "user-a") is None

    # Explicit delete after re-creating
    store.set_session_state("sess-1", "user-a", {"status": "running"})
    assert store.delete_session_state("sess-1", "user-a") is True
    assert store.get_session_state("sess-1", "user-a") is None


def test_debate_history_append_cap_and_tenant_isolation(store):
    store.set_debate_history("sess-2", "user-a", {"overall_outcome": "converged"})
    assert store.get_debate_history("sess-2", "user-a") is not None
    assert store.get_debate_history("sess-2", "user-b") is None
    assert store.append_debate_event("sess-2", "user-b", {"sequence_number": 99}) is False
    assert store.clear_debate_history("sess-2", "user-b") is False

    for seq in range(1, 6):
        assert store.append_debate_event(
            "sess-2",
            "user-a",
            {"sequence_number": seq, "event_type": "challenge"},
            max_events=3,
        )

    history = store.get_debate_history("sess-2", "user-a")
    assert history is not None
    assert [e["sequence_number"] for e in history["events"]] == [3, 4, 5]

    assert store.clear_debate_history("sess-2", "user-a") is True
    assert store.get_debate_history("sess-2", "user-a") is None


def test_concurrent_debate_event_appends_thread_safe(store):
    def _worker(idx: int) -> bool:
        return store.append_debate_event(
            "sess-conc",
            "user-a",
            {"sequence_number": idx, "event_type": "rebuttal"},
            max_events=50,
        )

    with ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(_worker, range(1, 25)))

    assert all(results)
    history = store.get_debate_history("sess-conc", "user-a")
    assert history is not None
    assert len(history["events"]) == 24
    assert {e["sequence_number"] for e in history["events"]} == set(range(1, 25))


def test_rate_limit_in_memory_fallback_and_concurrency(store):
    def _consume(_: int) -> bool:
        return store.consume_rate_limit_token("user-a", "analysis", limit=3, window_seconds=2).allowed

    with ThreadPoolExecutor(max_workers=6) as pool:
        outcomes = list(pool.map(_consume, range(6)))

    assert outcomes.count(True) == 3
    assert outcomes.count(False) == 3

    # Wait for window reset
    time.sleep(2.05)
    r_after = store.consume_rate_limit_token("user-a", "analysis", limit=3, window_seconds=2)
    assert r_after.allowed is True
    assert r_after.remaining == 2
    assert r_after.degraded_fallback is True

    with pytest.raises(ValueError):
        store.consume_rate_limit_token("user-a", "analysis", limit=0, window_seconds=60)


def test_rate_limit_redis_atomic_lua_and_failure_fallback():
    mock_backend = MagicMock(spec=RedisCacheBackend)
    mock_backend.backend_name = "redis"
    mock_backend.is_healthy.return_value = True
    mock_client = MagicMock()
    mock_client.eval.side_effect = [
        [1, 60],
        [2, 59],
        [3, 58],
        ConnectionError("Redis connection dropped mid-request"),
    ]
    mock_backend._client = mock_client

    cm = CacheManager(backend=mock_backend)
    store = RedisSessionAndDebateStore(cache_manager=cm)

    res1 = store.consume_rate_limit_token("usr-1", "api", limit=2, window_seconds=60)
    res2 = store.consume_rate_limit_token("usr-1", "api", limit=2, window_seconds=60)
    res3 = store.consume_rate_limit_token("usr-1", "api", limit=2, window_seconds=60)

    assert res1.allowed is True and res1.remaining == 1 and res1.degraded_fallback is False
    assert res2.allowed is True and res2.remaining == 0 and res2.degraded_fallback is False
    assert res3.allowed is False and res3.remaining == 0 and res3.degraded_fallback is False
    mock_client.eval.assert_any_call(RATE_LIMIT_LUA, 1, "medoracle:ratelimit:api:usr-1", 60)

    # Redis eval failure degrades cleanly to per-process memory without crashing
    res4 = store.consume_rate_limit_token("usr-1", "api", limit=2, window_seconds=60)
    assert res4.degraded_fallback is True
    assert res4.allowed is True


def test_redis_unavailable_fallback_health_states_and_serialization(monkeypatch):
    # 1. Unreachable Redis URL degrades to InMemoryCacheBackend and reports degraded_memory_fallback
    monkeypatch.setenv("REDIS_URL", "redis://127.0.0.1:6399/0")
    get_settings.cache_clear()
    CacheManager.reset_instance()
    try:
        cm = CacheManager.get_instance()
        store = RedisSessionAndDebateStore(cache_manager=cm)
        health = store.health_check()
        assert health["backend_type"] == "in_memory"
        assert health["redis_configured"] is True
        assert health["fallback_active"] is True
        assert health["status"] == "degraded_memory_fallback"
        assert health["healthy"] is True

        # Corrupt raw cache JSON deserialization fails safely -> None
        raw_backend = getattr(cm, "_backend")
        raw_backend.set("medoracle:session:corrupt", "{not-valid-json", ttl=60)
        assert store.get_session_state("corrupt", "user-a") is None

        # Disabled cache state
        cm.enabled = False
        assert store.health_check()["status"] == "disabled"
    finally:
        monkeypatch.delenv("REDIS_URL", raising=False)
        get_settings.cache_clear()
        CacheManager.reset_instance()

    # 2. Unhealthy Redis backend reports unhealthy_redis
    bad_redis = MagicMock(spec=RedisCacheBackend)
    bad_redis.backend_name = "redis"
    bad_redis.is_healthy.return_value = False
    bad_redis._client = None
    unhealthy_store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=bad_redis))
    u_health = unhealthy_store.health_check()
    assert u_health["status"] == "unhealthy_redis"
    assert u_health["healthy"] is False


def test_cross_tenant_overwrite_rejected_and_ownership_preserved() -> None:
    """Existing session/debate owned by user_a cannot be overwritten by user_b."""
    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))

    assert store.set_session_state(
        "sess-own-1",
        "user-a",
        {"status": "running", "user_id": "spoofed-user"},
    )
    # Spoofed user_id inside payload must not override explicit user_a
    owned = store.get_session_state("sess-own-1", "user-a")
    assert owned is not None
    assert owned["user_id"] == "user-a"

    # user_b attempting to overwrite sess-own-1 must be rejected
    assert not store.set_session_state("sess-own-1", "user-b", {"status": "hijacked"})
    # user_a's state must remain intact
    after = store.get_session_state("sess-own-1", "user-a")
    assert after is not None
    assert after["status"] == "running"
    assert after["user_id"] == "user-a"

    # Same protection applies to debate history
    assert store.set_debate_history("sess-own-1", "user-a", {"events": [{"step": 1}]})
    assert not store.set_debate_history("sess-own-1", "user-b", {"events": [{"step": 99}]})
    debate = store.get_debate_history("sess-own-1", "user-a")
    assert debate is not None
    assert debate["user_id"] == "user-a"
    assert debate["events"] == [{"step": 1}]


def test_redis_cas_retry_exhaustion_and_delete_ownership() -> None:
    """CAS retry exhaustion must fail closed without unprotected set; CAS delete checks ownership."""
    class WatchError(Exception):
        pass

    mock_pipe = MagicMock()
    mock_pipe.get.return_value = None
    mock_pipe.execute.side_effect = WatchError("conflict")

    mock_client = MagicMock()
    mock_client.pipeline.return_value = mock_pipe

    mock_redis_backend = MagicMock(spec=RedisCacheBackend)
    mock_redis_backend.backend_name = "redis"
    mock_redis_backend.is_healthy.return_value = True
    mock_redis_backend._client = mock_client

    cache_manager = CacheManager(backend=mock_redis_backend)
    cache_manager.set = MagicMock(side_effect=AssertionError("Must not fall back to unprotected set"))
    store = RedisSessionAndDebateStore(cache_manager=cache_manager)

    assert store.update_session_progress("sess-cas", "user-a", progress_percent=50) is None
    assert store.append_debate_event("sess-cas", "user-a", {"agent": "cardio"}) is False

    # Verify CAS delete rejects cross-tenant delete and allows owner delete
    del_pipe = MagicMock()
    del_pipe.get.return_value = '{"user_id": "user-a", "status": "running"}'
    del_pipe.execute.return_value = [1]
    mock_client.pipeline.return_value = del_pipe

    assert store.delete_session_state("sess-cas", "user-b") is False
    del_pipe.delete.assert_not_called()

    assert store.delete_session_state("sess-cas", "user-a") is True
    del_pipe.delete.assert_called_once()

