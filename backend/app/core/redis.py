"""Redis Session State, Debate History Cache & Rate-Limit Store (Step 15.1).

Builds on CacheManager (Redis 8.1.0 with zero-downtime InMemory fallback on Windows)
to store:
1. Active analysis session state & progress snapshots (tenant-scoped by user_id).
2. Multi-agent debate history & ordered live event buffers (tenant-scoped).
3. Fixed-window rate-limiting token counters:
   - Atomic Redis Lua script (INCR + EXPIRE/TTL heal in one server-side operation).
   - Thread-safe per-process InMemory fallback when Redis is unavailable
     (NOTE: per-process memory fallback is NOT shared across multiple Celery/Uvicorn workers).
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
import logging
import threading
import time
from typing import Any, Dict, Optional

from app.core.cache import CacheManager, RedisCacheBackend, deserialize_data, serialize_data
from app.core.config import get_settings

logger = logging.getLogger("medoracle.redis_store")

DEFAULT_SESSION_STATE_TTL = 3600
DEFAULT_DEBATE_HISTORY_TTL = 3600

# Atomic server-side Lua script: increments counter and guarantees TTL is always set.
# Prevents a crash between INCR and EXPIRE from leaving a permanent key without expiration.
_RATE_LIMIT_LUA = """
local current = redis.call('INCR', KEYS[1])
local ttl = redis.call('TTL', KEYS[1])
if current == 1 or ttl < 0 then
    redis.call('EXPIRE', KEYS[1], tonumber(ARGV[1]))
    ttl = tonumber(ARGV[1])
end
return {current, ttl}
"""


@dataclass(frozen=True)
class RateLimitResult:
    """Outcome of consuming a rate-limit token."""

    allowed: bool
    remaining: int
    limit: int
    reset_after_seconds: int
    degraded_fallback: bool = False


class RedisSessionAndDebateStore:
    """Tenant-safe store for active analysis sessions, debate history, and rate-limit tokens."""

    def __init__(self, cache_manager: Optional[CacheManager] = None):
        self._cache = cache_manager or CacheManager.get_instance()
        self._lock = threading.Lock()
        self._memory_rate_windows: Dict[str, tuple[int, float]] = {}

    def _session_key(self, session_id: str) -> str:
        return self._cache.build_key("session", session_id)

    def _debate_key(self, session_id: str) -> str:
        return self._cache.build_key("debate", session_id)

    def _rate_key(self, scope: str, subject: str) -> str:
        return self._cache.build_key("ratelimit", scope, subject)

    @staticmethod
    def _effective_ttl(ttl: Optional[int], default: int) -> int:
        if ttl is None or ttl <= 0:
            return default
        return int(ttl)

    def _get_healthy_redis_client(self) -> Optional[Any]:
        backend = self._cache._backend  # noqa: SLF001
        if isinstance(backend, RedisCacheBackend) and backend._client is not None:  # noqa: SLF001
            if backend.is_healthy():
                return backend._client  # noqa: SLF001
        return None

    def _redis_cas_update(
        self,
        client: Any,
        key: str,
        user_id: str,
        mutator: Any,
        ttl: int,
        max_retries: int = 4,
    ) -> Optional[Dict[str, Any]]:
        """Execute optimistic WATCH/MULTI/EXEC read-modify-write for multi-worker Redis safety."""
        for _ in range(max_retries):
            pipe = client.pipeline()
            try:
                pipe.watch(key)
                raw = pipe.get(key)
                existing: Optional[Dict[str, Any]] = None
                if raw is not None:
                    decoded = deserialize_data(raw)
                    if isinstance(decoded, dict):
                        if decoded.get("user_id") != user_id:
                            pipe.unwatch()
                            return None
                        existing = decoded

                updated = mutator(existing)
                serialized = serialize_data(updated)
                pipe.multi()
                pipe.setex(key, ttl, serialized)
                pipe.execute()
                return updated
            except Exception as exc:
                # WatchError or transient connection drop -> retry or degrade
                if exc.__class__.__name__ == "WatchError":
                    continue
                logger.warning("Redis CAS update failed for %s: %s", key, exc)
                return None
            finally:
                try:
                    pipe.reset()
                except Exception:
                    pass
        return None

    # ------------------------------------------------------------------
    # 1. Active Analysis Session State
    # ------------------------------------------------------------------
    def set_session_state(
        self,
        session_id: str,
        user_id: str,
        state: Dict[str, Any],
        ttl: int = DEFAULT_SESSION_STATE_TTL,
    ) -> bool:
        """Persist active analysis session state bound to user_id."""
        if not session_id or not user_id:
            raise ValueError("session_id and user_id are required")
        eff_ttl = self._effective_ttl(ttl, DEFAULT_SESSION_STATE_TTL)
        payload = {
            **state,
            "session_id": session_id,
            "user_id": user_id,
            "updated_at": datetime.now(timezone.utc).isoformat(),
        }
        return self._cache.set(self._session_key(session_id), payload, ttl=eff_ttl)

    def get_session_state(
        self,
        session_id: str,
        user_id: str,
    ) -> Optional[Dict[str, Any]]:
        """Retrieve session state only if owned by user_id."""
        if not session_id or not user_id:
            return None
        cached = self._cache.get(self._session_key(session_id))
        if not isinstance(cached, dict):
            return None
        if cached.get("user_id") != user_id:
            return None
        return cached

    def update_session_progress(
        self,
        session_id: str,
        user_id: str,
        *,
        status: Optional[str] = None,
        current_phase: Optional[str] = None,
        progress_percent: Optional[int] = None,
        extra: Optional[Dict[str, Any]] = None,
        ttl: int = DEFAULT_SESSION_STATE_TTL,
    ) -> Optional[Dict[str, Any]]:
        """Update progress fields on an owned session state snapshot (multi-worker safe)."""
        if not session_id or not user_id:
            raise ValueError("session_id and user_id are required")
        eff_ttl = self._effective_ttl(ttl, DEFAULT_SESSION_STATE_TTL)
        key = self._session_key(session_id)

        def _mutate(existing: Optional[Dict[str, Any]]) -> Dict[str, Any]:
            base = (
                dict(existing)
                if existing is not None
                else {"session_id": session_id, "user_id": user_id}
            )
            if status is not None:
                base["status"] = status
            if current_phase is not None:
                base["current_phase"] = current_phase
            if progress_percent is not None:
                base["progress_percent"] = max(0, min(100, int(progress_percent)))
            if extra:
                for k, v in extra.items():
                    if k not in {"session_id", "user_id"}:
                        base[k] = v
            base["updated_at"] = datetime.now(timezone.utc).isoformat()
            return base

        redis_client = self._get_healthy_redis_client()
        if redis_client is not None:
            cas_result = self._redis_cas_update(redis_client, key, user_id, _mutate, eff_ttl)
            if cas_result is not None:
                return cas_result

        with self._lock:
            raw_existing = self._cache.get(key)
            if isinstance(raw_existing, dict) and raw_existing.get("user_id") != user_id:
                return None
            existing = raw_existing if isinstance(raw_existing, dict) else None
            updated = _mutate(existing)
            self._cache.set(key, updated, ttl=eff_ttl)
            return updated

    def delete_session_state(self, session_id: str, user_id: str) -> bool:
        """Delete session state only if owned by user_id."""
        if self.get_session_state(session_id, user_id) is None:
            return False
        return self._cache.delete(self._session_key(session_id))

    # ------------------------------------------------------------------
    # 2. Multi-Agent Debate History Cache
    # ------------------------------------------------------------------
    def set_debate_history(
        self,
        session_id: str,
        user_id: str,
        debate_payload: Dict[str, Any],
        ttl: int = DEFAULT_DEBATE_HISTORY_TTL,
    ) -> bool:
        """Cache multi-agent debate transcript/summary bound to user_id."""
        if not session_id or not user_id:
            raise ValueError("session_id and user_id are required")
        eff_ttl = self._effective_ttl(ttl, DEFAULT_DEBATE_HISTORY_TTL)
        payload = {
            **debate_payload,
            "session_id": session_id,
            "user_id": user_id,
            "cached_at": datetime.now(timezone.utc).isoformat(),
        }
        return self._cache.set(self._debate_key(session_id), payload, ttl=eff_ttl)

    def get_debate_history(
        self,
        session_id: str,
        user_id: str,
    ) -> Optional[Dict[str, Any]]:
        """Retrieve cached debate history only if owned by user_id."""
        if not session_id or not user_id:
            return None
        cached = self._cache.get(self._debate_key(session_id))
        if not isinstance(cached, dict):
            return None
        if cached.get("user_id") != user_id:
            return None
        return cached

    def append_debate_event(
        self,
        session_id: str,
        user_id: str,
        event: Dict[str, Any],
        *,
        max_events: int = 500,
        ttl: int = DEFAULT_DEBATE_HISTORY_TTL,
    ) -> bool:
        """Append an ordered debate event to the session's cached event buffer."""
        if not session_id or not user_id:
            raise ValueError("session_id and user_id are required")
        if max_events <= 0:
            raise ValueError("max_events must be positive")
        eff_ttl = self._effective_ttl(ttl, DEFAULT_DEBATE_HISTORY_TTL)
        key = self._debate_key(session_id)

        def _mutate(existing: Optional[Dict[str, Any]]) -> Dict[str, Any]:
            if existing is None:
                payload: Dict[str, Any] = {
                    "session_id": session_id,
                    "user_id": user_id,
                    "events": [],
                }
            else:
                payload = dict(existing)
            events = list(payload.get("events") or [])
            events.append(event)
            if len(events) > max_events:
                events = events[-max_events:]
            payload["events"] = events
            payload["cached_at"] = datetime.now(timezone.utc).isoformat()
            return payload

        redis_client = self._get_healthy_redis_client()
        if redis_client is not None:
            cas_result = self._redis_cas_update(redis_client, key, user_id, _mutate, eff_ttl)
            if cas_result is not None:
                return True

        with self._lock:
            raw_existing = self._cache.get(key)
            if isinstance(raw_existing, dict) and raw_existing.get("user_id") != user_id:
                return False
            existing = raw_existing if isinstance(raw_existing, dict) else None
            updated = _mutate(existing)
            return self._cache.set(key, updated, ttl=eff_ttl)

    def clear_debate_history(self, session_id: str, user_id: str) -> bool:
        """Clear cached debate history only if owned by user_id."""
        if self.get_debate_history(session_id, user_id) is None:
            return False
        return self._cache.delete(self._debate_key(session_id))

    # ------------------------------------------------------------------
    # 3. Rate Limiting Tokens (Atomic Redis Lua or Thread-Safe Memory Fallback)
    # ------------------------------------------------------------------
    def consume_rate_limit_token(
        self,
        subject: str,
        scope: str,
        *,
        limit: int = 60,
        window_seconds: int = 60,
    ) -> RateLimitResult:
        """Consume one token in a fixed window for (scope, subject)."""
        if limit <= 0 or window_seconds <= 0:
            raise ValueError("limit and window_seconds must be positive integers")

        key = self._rate_key(scope, subject)
        redis_client = self._get_healthy_redis_client()

        if redis_client is not None:
            try:
                res = redis_client.eval(_RATE_LIMIT_LUA, 1, key, int(window_seconds))
                count = int(res[0])
                ttl_rem = int(res[1])
                reset_after = ttl_rem if ttl_rem > 0 else window_seconds
                return RateLimitResult(
                    allowed=count <= limit,
                    remaining=max(0, limit - count),
                    limit=limit,
                    reset_after_seconds=reset_after,
                    degraded_fallback=False,
                )
            except Exception as exc:
                logger.warning(
                    "Redis atomic rate-limit failed for %s (%s). Degrading to per-process memory.",
                    key,
                    exc,
                )

        now = time.monotonic()
        with self._lock:
            entry = self._memory_rate_windows.get(key)
            if entry is None or now >= entry[1]:
                expires_at = now + window_seconds
                count = 1
            else:
                count = entry[0] + 1
                expires_at = entry[1]
            self._memory_rate_windows[key] = (count, expires_at)
            reset_after = max(1, int(round(expires_at - now)))
            return RateLimitResult(
                allowed=count <= limit,
                remaining=max(0, limit - count),
                limit=limit,
                reset_after_seconds=reset_after,
                degraded_fallback=True,
            )

    # ------------------------------------------------------------------
    # 4. Diagnostics
    # ------------------------------------------------------------------
    def health_check(self) -> Dict[str, Any]:
        """Return active backend health, fallback state, and hit/miss telemetry."""
        settings = get_settings()
        redis_configured = bool(settings.redis_url)
        backend_type = self._cache.backend_type
        healthy = self._cache.is_healthy()
        fallback_active = redis_configured and backend_type != "redis"

        if not self._cache.enabled:
            status = "disabled"
        elif backend_type == "redis":
            status = "healthy_redis" if healthy else "unhealthy_redis"
        elif fallback_active:
            status = "degraded_memory_fallback"
        else:
            status = "in_memory_local"

        return {
            "status": status,
            "backend_type": backend_type,
            "healthy": healthy,
            "redis_configured": redis_configured,
            "fallback_active": fallback_active,
            "cache_enabled": self._cache.enabled,
            "hits": self._cache.hits,
            "misses": self._cache.misses,
        }
