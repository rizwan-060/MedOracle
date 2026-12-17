"""Integration tests for Step 17.2 (/result, /debate, /reasoning-graph, /counterfactual)."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any, Dict
from unittest.mock import patch

from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.core.cache import CacheManager, InMemoryCacheBackend
from app.core.redis import RedisSessionAndDebateStore
from app.database.models import AgentOutput, AnalysisSession, DebateEventRecord, User


def _auth_headers(client: TestClient, email: str) -> Dict[str, str]:
    client.post(
        "/api/v1/auth/register",
        json={"email": email, "full_name": "Results Patient", "password": "Password123!"},
    )
    tok = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": "Password123!"},
    ).json()["access_token"]
    return {"Authorization": f"Bearer {tok}"}


def test_step_17_2_endpoints_auth_and_cross_tenant_isolation(
    client: TestClient, db_session: Session
) -> None:
    for suffix in ("result", "debate", "reasoning-graph", "counterfactual"):
        assert client.get(f"/api/v1/analysis/nonexistent/{suffix}").status_code == 401

    ha = _auth_headers(client, "res_owner@medoracle.ai")
    hb = _auth_headers(client, "res_other@medoracle.ai")

    owner = db_session.query(User).filter(User.email == "res_owner@medoracle.ai").first()
    assert owner is not None

    sess = AnalysisSession(
        user_id=owner.id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        urgency_level="high",
        consensus_score=87.5,
        debate_rounds_count=2,
        has_minority_dissent=True,
        consensus_verdict={
            "primary_diagnoses": ["Coronary Artery Disease"],
            "overall_urgency": "high",
            "consensus_confidence": 87.5,
        },
        debate_summary={
            "debate_transcript": {"rounds": [{"step": 1, "phase": "challenge_round"}], "rebuttals": []},
            "contradiction_result": {"contradictions_found": 1},
            "recalibration_result": {"adjusted": True},
        },
        disease_trajectory={"horizon_years": [1, 5, 10], "baseline_risk": 22.4},
        counterfactuals=[
            {"intervention": "smoking_cessation", "risk_delta_percent": -7.2},
            {"intervention": "aerobic_exercise", "risk_delta_percent": -4.1},
        ],
        recommended_specialty="Cardiology",
        doctor_recommendations=[{"name": "Dr. Heart", "specialty": "Cardiology"}],
        completed_at=datetime.now(timezone.utc),
    )
    db_session.add(sess)
    db_session.flush()

    db_session.add(
        AgentOutput(
            analysis_session_id=sess.id,
            agent_role="symptom_agent",
            findings="Exertional chest tightness.",
            confidence=85.0,
            reasoning_chain=["Chest tightness on exertion"],
            evidence=["Severity 8/10"],
            challenges=[],
        )
    )
    db_session.add(
        DebateEventRecord(
            session_id=sess.id,
            sequence_number=1,
            event_type="challenge_raised",
            agent_role="medical_history_agent",
            payload={"target": "symptom_agent", "note": "Check family history"},
        )
    )
    db_session.commit()

    # Cross-tenant & nonexistent rejected with 403
    for suffix in ("result", "debate", "reasoning-graph", "counterfactual"):
        assert client.get(f"/api/v1/analysis/{sess.id}/{suffix}", headers=hb).status_code == 403
        assert client.get(f"/api/v1/analysis/missing-id/{suffix}", headers=ha).status_code == 403

    # 1. /result
    r_res = client.get(f"/api/v1/analysis/{sess.id}/result", headers=ha)
    assert r_res.status_code == 200
    res_data = r_res.json()
    assert res_data["session_id"] == sess.id
    assert res_data["status"] == "completed"
    assert res_data["consensus_score"] == 87.5
    assert res_data["urgency_level"] == "high"
    assert res_data["recommended_specialty"] == "Cardiology"
    assert len(res_data["agent_outputs"]) == 1
    assert len(res_data["counterfactuals"]) == 2
    assert "does NOT provide a medical diagnosis" in res_data["disclaimer"]

    # 2. /debate
    d_res = client.get(f"/api/v1/analysis/{sess.id}/debate", headers=ha)
    assert d_res.status_code == 200
    d_data = d_res.json()
    assert d_data["session_id"] == sess.id
    assert d_data["debate_rounds_count"] == 2
    assert d_data["has_minority_dissent"] is True
    assert d_data["transcript"] == {"rounds": [{"step": 1, "phase": "challenge_round"}], "rebuttals": []}
    assert d_data["contradiction_result"] == {"contradictions_found": 1}
    assert d_data["recalibration_result"] == {"adjusted": True}
    assert len(d_data["events"]) == 1
    assert d_data["events"][0]["event_type"] == "challenge_raised"

    # 3. /counterfactual
    c_res = client.get(f"/api/v1/analysis/{sess.id}/counterfactual", headers=ha)
    assert c_res.status_code == 200
    c_data = c_res.json()
    assert c_data["session_id"] == sess.id
    assert c_data["scenario_count"] == 2
    assert c_data["counterfactuals"][0]["intervention"] == "smoking_cessation"
    assert c_data["disease_trajectory"]["baseline_risk"] == 22.4

    # 4. /reasoning-graph
    g_res = client.get(f"/api/v1/analysis/{sess.id}/reasoning-graph", headers=ha)
    assert g_res.status_code == 200
    assert len(g_res.json()["nodes"]) >= 1


def test_debate_redis_fallback_and_graceful_degradation(
    client: TestClient, db_session: Session
) -> None:
    ha = _auth_headers(client, "res_redis@medoracle.ai")
    owner = db_session.query(User).filter(User.email == "res_redis@medoracle.ai").first()
    assert owner is not None

    sess = AnalysisSession(
        user_id=owner.id,
        status="running",
        current_phase="debating",
        progress_percent=60,
    )
    db_session.add(sess)
    db_session.commit()

    # Empty DB events -> uses Redis debate history when available
    store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    store.append_debate_event(sess.id, owner.id, {"event_type": "agent_turn", "agent": "lab_agent"})
    with patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=store):
        res_cached = client.get(f"/api/v1/analysis/{sess.id}/debate", headers=ha)
    assert res_cached.status_code == 200
    assert len(res_cached.json()["events"]) == 1
    assert res_cached.json()["events"][0]["agent"] == "lab_agent"

    # Broken Redis -> degrades cleanly to empty events list
    class _BrokenStore:
        def get_debate_history(self, *args: Any, **kwargs: Any) -> Any:
            raise ConnectionError("Redis unavailable")

    with patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=_BrokenStore()):
        res_err = client.get(f"/api/v1/analysis/{sess.id}/debate", headers=ha)
    assert res_err.status_code == 200
    assert res_err.json()["events"] == []

    # Empty Redis history -> safe empty list
    empty_store = RedisSessionAndDebateStore(cache_manager=CacheManager(backend=InMemoryCacheBackend()))
    with patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=empty_store):
        res_empty = client.get(f"/api/v1/analysis/{sess.id}/debate", headers=ha)
    assert res_empty.status_code == 200
    assert res_empty.json()["events"] == []

    # Completed session with no DB events does NOT mask missing DB events via Redis
    sess.status = "completed"
    sess.current_phase = "completed"
    sess.progress_percent = 100
    db_session.commit()
    with patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=store):
        res_term = client.get(f"/api/v1/analysis/{sess.id}/debate", headers=ha)
    assert res_term.status_code == 200
    assert res_term.json()["events"] == []


def test_result_preserves_zero_false_empty_null_and_non_completed_states(
    client: TestClient, db_session: Session
) -> None:
    ha = _auth_headers(client, "res_states@medoracle.ai")
    owner = db_session.query(User).filter(User.email == "res_states@medoracle.ai").first()
    assert owner is not None

    for st in ("pending", "queued", "running", "retrying", "failed"):
        sess = AnalysisSession(
            user_id=owner.id,
            status=st,
            current_phase=st,
            progress_percent=0 if st in ("pending", "queued") else 40,
            error_message="Worker failed" if st == "failed" else None,
        )
        db_session.add(sess)
        db_session.commit()
        r = client.get(f"/api/v1/analysis/{sess.id}/result", headers=ha)
        assert r.status_code == 200
        body = r.json()
        assert body["status"] == st
        assert body["completed_at"] is None
        if st == "failed":
            assert body["error_message"] == "Worker failed"

    # Zero, False, empty list, None preservation + empty counterfactuals
    zero_sess = AnalysisSession(
        user_id=owner.id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        consensus_score=0.0,
        has_minority_dissent=False,
        counterfactuals=[],
        doctor_recommendations=[],
        disease_trajectory=None,
        completed_at=datetime.now(timezone.utc),
    )
    db_session.add(zero_sess)
    db_session.commit()

    zr = client.get(f"/api/v1/analysis/{zero_sess.id}/result", headers=ha)
    assert zr.status_code == 200
    zd = zr.json()
    assert zd["consensus_score"] == 0.0
    assert zd["has_minority_dissent"] is False
    assert zd["counterfactuals"] == []
    assert zd["doctor_recommendations"] == []
    assert zd["disease_trajectory"] is None

    cf = client.get(f"/api/v1/analysis/{zero_sess.id}/counterfactual", headers=ha)
    assert cf.status_code == 200
    cfd = cf.json()
    assert cfd["counterfactuals"] == []
    assert cfd["scenario_count"] == 0
    assert cfd["disease_trajectory"] is None
    assert "heuristic" in cfd["disclaimer"].lower()


def test_debate_deterministic_sequence_and_read_only_call_graph(
    client: TestClient, db_session: Session
) -> None:
    ha = _auth_headers(client, "res_ro@medoracle.ai")
    owner = db_session.query(User).filter(User.email == "res_ro@medoracle.ai").first()
    assert owner is not None

    sess = AnalysisSession(
        user_id=owner.id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        completed_at=datetime.now(timezone.utc),
    )
    db_session.add(sess)
    db_session.flush()
    db_session.add(DebateEventRecord(session_id=sess.id, sequence_number=3, event_type="e3", payload={}))
    db_session.add(DebateEventRecord(session_id=sess.id, sequence_number=1, event_type="e1", payload={}))
    db_session.add(DebateEventRecord(session_id=sess.id, sequence_number=2, event_type="e2", payload={}))
    db_session.commit()

    with (
        patch("app.services.analysis_orchestrator.run_clinical_graph", side_effect=AssertionError("Must not run graph")),
        patch("app.services.analysis_orchestrator.RealtimePredictor.get_instance", side_effect=AssertionError("Must not predict")),
        patch("app.services.analysis_orchestrator.dispatch_multi_agent_analysis", side_effect=AssertionError("Must not dispatch")),
    ):
        assert client.get(f"/api/v1/analysis/{sess.id}/result", headers=ha).status_code == 200
        d_res = client.get(f"/api/v1/analysis/{sess.id}/debate", headers=ha)
        assert d_res.status_code == 200
        assert [ev["sequence_number"] for ev in d_res.json()["events"]] == [1, 2, 3]
        assert client.get(f"/api/v1/analysis/{sess.id}/counterfactual", headers=ha).status_code == 200
        assert client.get(f"/api/v1/analysis/{sess.id}/reasoning-graph", headers=ha).status_code == 200
