"""Integration tests for Step 17.1 (/api/v1/analysis/start and /{session_id}/status)."""

from __future__ import annotations

from typing import Any, Dict
from unittest.mock import patch

from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.core.cache import CacheManager, InMemoryCacheBackend
from app.core.redis import RedisSessionAndDebateStore
from app.database.models import AnalysisSession


def _auth_headers(client: TestClient, email: str) -> Dict[str, str]:
    client.post(
        "/api/v1/auth/register",
        json={"email": email, "full_name": "Async Patient", "password": "Password123!"},
    )
    tok = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": "Password123!"},
    ).json()["access_token"]
    return {"Authorization": f"Bearer {tok}"}


def test_start_and_status_auth_and_cross_tenant_isolation(client: TestClient) -> None:
    assert client.post("/api/v1/analysis/start").status_code == 401
    assert client.get("/api/v1/analysis/nonexistent/status").status_code == 401

    ha = _auth_headers(client, "async_a@medoracle.ai")
    hb = _auth_headers(client, "async_b@medoracle.ai")

    sym_a = client.post(
        "/api/v1/symptoms/",
        headers=ha,
        json={"reported_text": "Fatigue and shortness of breath", "severity_self_rating": 5},
    )
    assert sym_a.status_code == 201
    sym_a_id = sym_a.json()["id"]

    # User B cannot attach User A's symptom_report_id
    bad_start = client.post(
        "/api/v1/analysis/start",
        headers=hb,
        json={"symptom_report_id": sym_a_id},
    )
    assert bad_start.status_code == 403

    # Start for User A with mocked background execution so we inspect queued state
    with patch(
        "app.services.analysis_orchestrator.dispatch_multi_agent_analysis",
        return_value={
            "dispatch_mode": "celery",
            "distributed_worker": True,
            "task_id": "celery-job-1",
            "status": "queued",
        },
    ):
        start_res = client.post(
            "/api/v1/analysis/start",
            headers=ha,
            json={"symptom_report_id": sym_a_id},
        )
    assert start_res.status_code == 202, start_res.text
    payload = start_res.json()
    assert payload["status"] == "queued"
    assert payload["dispatch_mode"] == "celery"
    assert payload["distributed_worker"] is True
    assert payload["task_id"] == "celery-job-1"
    session_id = payload["session_id"]

    # User A can poll status; User B gets 403
    status_a = client.get(f"/api/v1/analysis/{session_id}/status", headers=ha)
    assert status_a.status_code == 200
    assert status_a.json()["session_id"] == session_id
    assert status_a.json()["status"] == "queued"
    assert status_a.json()["progress_percent"] == 0

    assert client.get(f"/api/v1/analysis/{session_id}/status", headers=hb).status_code == 403
    assert client.get("/api/v1/analysis/missing-id/status", headers=ha).status_code == 403


def test_status_sanitizes_claim_token_and_respects_terminal_db_state(
    client: TestClient, db_session: Session
) -> None:
    ha = _auth_headers(client, "async_term@medoracle.ai")

    with patch(
        "app.services.analysis_orchestrator.dispatch_multi_agent_analysis",
        return_value={"dispatch_mode": "fastapi_background_tasks", "distributed_worker": False, "status": "queued"},
    ):
        start_res = client.post("/api/v1/analysis/start", headers=ha)
    assert start_res.status_code == 202
    sid = start_res.json()["session_id"]

    row = db_session.get(AnalysisSession, sid)
    assert row is not None
    row.status = "running"
    row.current_phase = "running:secretclaim1234"
    row.progress_percent = 35
    db_session.commit()

    st_run = client.get(f"/api/v1/analysis/{sid}/status", headers=ha)
    assert st_run.status_code == 200
    assert "secretclaim" not in st_run.json()["current_phase"]
    assert st_run.json()["current_phase"] == "langgraph_orchestration"

    # Terminal DB state overrides stale Redis state
    stale_store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    stale_store.set_session_state(sid, row.user_id, {"status": "running", "progress_percent": 40})

    row.status = "completed"
    row.current_phase = "completed"
    row.progress_percent = 100
    db_session.commit()

    with patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=stale_store):
        st_done = client.get(f"/api/v1/analysis/{sid}/status", headers=ha)
    assert st_done.status_code == 200
    assert st_done.json()["status"] == "completed"
    assert st_done.json()["progress_percent"] == 100


def test_start_with_background_tasks_fallback_completes_pipeline(
    client: TestClient, db_session: Session
) -> None:
    ha = _auth_headers(client, "async_bg@medoracle.ai")
    assert client.post(
        "/api/v1/symptoms/",
        headers=ha,
        json={"reported_text": "Chest pain and dizziness", "severity_self_rating": 6},
    ).status_code == 201

    mock_graph: Dict[str, Any] = {
        "consensus_resolution": {"primary_diagnoses": ["Angina"], "claim_resolutions": [{"final_confidence": 80.0}]},
        "reasoning_graph": {"nodes": [], "edges": [], "schema_version": "1.0.0"},
    }
    with (
        patch("app.tasks.analysis_tasks.is_celery_broker_configured", return_value=False),
        patch("app.tasks.analysis_tasks.SessionLocal", lambda: db_session),
        patch("app.tasks.analysis_tasks.run_clinical_graph", return_value=mock_graph),
    ):
        res = client.post("/api/v1/analysis/start", headers=ha)
    assert res.status_code == 202
    data = res.json()
    assert data["dispatch_mode"] == "fastapi_background_tasks"
    assert data["distributed_worker"] is False

    # TestClient runs BackgroundTasks before returning; DB should be completed
    st = client.get(f"/api/v1/analysis/{data['session_id']}/status", headers=ha)
    assert st.status_code == 200
    assert st.json()["status"] == "completed"
    assert st.json()["progress_percent"] == 100


def test_delay_timeout_fallback_plus_duplicate_celery_delivery_executes_once(
    client: TestClient, db_session: Session
) -> None:
    """If .delay() times out after broker enqueue and BackgroundTasks also runs, graph runs once."""
    from app.tasks.analysis_tasks import execute_multi_agent_analysis, run_multi_agent_analysis_task

    ha = _auth_headers(client, "async_dup@medoracle.ai")
    graph_calls = 0

    def _counting_graph(*args: Any, **kwargs: Any) -> Dict[str, Any]:
        nonlocal graph_calls
        graph_calls += 1
        return {
            "consensus_resolution": {"primary_diagnoses": ["Hypertension"], "claim_resolutions": [{"final_confidence": 82.0}]},
            "reasoning_graph": {"nodes": [], "edges": [], "schema_version": "1.0.0"},
        }

    with (
        patch("app.tasks.analysis_tasks.is_celery_broker_configured", return_value=True),
        patch(
            "app.tasks.analysis_tasks.celery_health_check",
            return_value={"broker_connected": True, "workers_available": True},
        ),
        patch.object(run_multi_agent_analysis_task, "delay", side_effect=TimeoutError("Broker ack timeout")),
        patch("app.tasks.analysis_tasks.SessionLocal", lambda: db_session),
        patch("app.tasks.analysis_tasks.run_clinical_graph", side_effect=_counting_graph),
    ):
        res = client.post("/api/v1/analysis/start", headers=ha)
        assert res.status_code == 202
        sid = res.json()["session_id"]
        row = db_session.get(AnalysisSession, sid)
        assert row is not None

        # Simulate the original Celery message arriving after BackgroundTasks already completed
        dup_res = execute_multi_agent_analysis(
            session_id=sid,
            user_id=row.user_id,
            state_payload={},
            session_factory=lambda: db_session,
        )

    assert graph_calls == 1
    assert dup_res["status"] == "completed"
    assert dup_res["skipped_duplicate"] is True


def test_production_disallows_silent_inline_fallback() -> None:
    """Production mode must raise rather than silently falling back to inline execution."""
    import pytest
    from types import SimpleNamespace
    from app.tasks.analysis_tasks import dispatch_multi_agent_analysis

    prod_settings = SimpleNamespace(app_env="production")
    with (
        patch("app.tasks.analysis_tasks.get_settings", return_value=prod_settings),
        patch("app.tasks.analysis_tasks.is_celery_broker_configured", return_value=False),
    ):
        with pytest.raises(RuntimeError, match="Inline execution fallback is disabled in production"):
            dispatch_multi_agent_analysis("sess-prod", "user-1", {})


def test_redis_status_consistency_bounds_degradation_and_failed_terminal(
    client: TestClient, db_session: Session
) -> None:
    """Verify Redis degradation, missing cache, progress bounds/no-regression, token sanitization, and failed terminal guard."""
    ha = _auth_headers(client, "async_redis@medoracle.ai")

    # Nonexistent symptom_report_id rejected with 403
    assert (
        client.post("/api/v1/analysis/start", headers=ha, json={"symptom_report_id": "nonexistent-sym"}).status_code
        == 403
    )

    with patch(
        "app.services.analysis_orchestrator.dispatch_multi_agent_analysis",
        return_value={"dispatch_mode": "fastapi_background_tasks", "distributed_worker": False, "status": "queued"},
    ):
        start_res = client.post("/api/v1/analysis/start", headers=ha)
    assert start_res.status_code == 202
    sid = start_res.json()["session_id"]

    row = db_session.get(AnalysisSession, sid)
    assert row is not None
    row.status = "running"
    row.current_phase = "running:tok1"
    row.progress_percent = 50
    db_session.commit()

    # 1. Missing/expired cache entry -> DB values returned cleanly
    empty_store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    with patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=empty_store):
        st = client.get(f"/api/v1/analysis/{sid}/status", headers=ha)
    assert st.status_code == 200
    assert st.json()["progress_percent"] == 50
    assert st.json()["current_phase"] == "langgraph_orchestration"

    # 2. Redis failure -> degrades gracefully to PostgreSQL
    class _BrokenStore:
        def get_session_state(self, *args: Any, **kwargs: Any) -> Any:
            raise ConnectionError("Redis down")

    with patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=_BrokenStore()):
        st_err = client.get(f"/api/v1/analysis/{sid}/status", headers=ha)
    assert st_err.status_code == 200
    assert st_err.json()["status"] == "running"
    assert st_err.json()["progress_percent"] == 50

    # 3. Stale lower progress in Redis cannot regress DB progress; bool is ignored
    stale_store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    stale_store.set_session_state(sid, row.user_id, {"status": "queued", "progress_percent": 10, "current_phase": "queued"})
    with patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=stale_store):
        st_no_regress = client.get(f"/api/v1/analysis/{sid}/status", headers=ha)
    assert st_no_regress.json()["progress_percent"] == 50
    assert st_no_regress.json()["status"] == "running"

    # 4. Higher Redis progress is clamped to 100 and sanitizes fencing tokens
    high_store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    high_store.set_session_state(
        sid,
        row.user_id,
        {"status": "running", "progress_percent": 140, "current_phase": "retrying:secret999"},
    )
    with patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=high_store):
        st_high = client.get(f"/api/v1/analysis/{sid}/status", headers=ha)
    assert st_high.json()["progress_percent"] == 100
    assert st_high.json()["current_phase"] == "retrying"
    assert "secret999" not in st_high.json()["current_phase"]

    # 5. Terminal 'failed' DB state cannot be resurrected by Redis
    row.status = "failed"
    row.current_phase = "failed"
    row.progress_percent = 100
    row.error_message = "Terminal error"
    db_session.commit()

    resurrect_store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    resurrect_store.set_session_state(sid, row.user_id, {"status": "running", "progress_percent": 80})
    with patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=resurrect_store):
        st_failed = client.get(f"/api/v1/analysis/{sid}/status", headers=ha)
    assert st_failed.json()["status"] == "failed"
    assert st_failed.json()["error"] == "Terminal error"
