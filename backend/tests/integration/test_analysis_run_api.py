"""Integration & migration tests for PatientProfile habit fields and /api/v1/analysis/{run,latest,history}."""

from __future__ import annotations

from pathlib import Path
from typing import Any, Dict
from unittest.mock import patch

import sqlalchemy as sa
from alembic import command as alembic_command
from alembic.config import Config as AlembicConfig
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.database.models import AnalysisSession, Doctor


def _register_and_auth_headers(client: TestClient, email: str) -> Dict[str, str]:
    reg = client.post(
        "/api/v1/auth/register",
        json={"email": email, "full_name": "Habit Test Patient", "password": "Password123!"},
    )
    assert reg.status_code in (200, 201), reg.text
    tok = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": "Password123!"},
    )
    assert tok.status_code == 200, tok.text
    access = tok.json()["access_token"]
    return {"Authorization": f"Bearer {access}"}


def test_patient_profile_habit_fields_boundaries_partial_and_nulls(client: TestClient) -> None:
    headers = _register_and_auth_headers(client, "habits_rt@medoracle.ai")

    # Boundaries + case-normalization + false vs null
    put_res = client.put(
        "/api/v1/patient/profile",
        headers=headers,
        json={
            "gender": "female",
            "height_cm": 165.0,
            "weight_kg": 62.0,
            "sleep_hours": 0.0,
            "daily_fruit_veg_intake": False,
            "stress_level": "  MoDeRaTe ",
        },
    )
    assert put_res.status_code == 200, put_res.text
    body = put_res.json()
    assert body["sleep_hours"] == 0.0
    assert body["daily_fruit_veg_intake"] is False
    assert body["stress_level"] == "moderate"

    # Partial update preserves omitted fields
    partial_res = client.put(
        "/api/v1/patient/profile",
        headers=headers,
        json={"sleep_hours": 24.0},
    )
    assert partial_res.status_code == 200
    assert partial_res.json()["sleep_hours"] == 24.0
    assert partial_res.json()["daily_fruit_veg_intake"] is False
    assert partial_res.json()["stress_level"] == "moderate"

    # Explicit null clears nullable field
    null_res = client.put(
        "/api/v1/patient/profile",
        headers=headers,
        json={"daily_fruit_veg_intake": None},
    )
    assert null_res.status_code == 200
    assert null_res.json()["daily_fruit_veg_intake"] is None

    # Invalid ranges/values rejected
    assert client.put("/api/v1/patient/profile", headers=headers, json={"sleep_hours": -0.1}).status_code == 422
    assert client.put("/api/v1/patient/profile", headers=headers, json={"sleep_hours": 24.1}).status_code == 422
    assert client.put("/api/v1/patient/profile", headers=headers, json={"stress_level": "extreme"}).status_code == 422


def test_alembic_007_upgrade_downgrade_reupgrade(tmp_path: Path, monkeypatch) -> None:
    from app.core.config import get_settings

    db_file = tmp_path / "alembic_007_test.db"
    db_url = f"sqlite:///{db_file}"
    monkeypatch.setenv("DATABASE_URL", db_url)
    get_settings.cache_clear()
    backend_dir = Path(__file__).resolve().parents[2]
    cfg = AlembicConfig(str(backend_dir / "alembic.ini"))
    cfg.set_main_option("script_location", str(backend_dir / "migrations"))
    cfg.set_main_option("sqlalchemy.url", db_url)

    try:
        alembic_command.upgrade(cfg, "head")
        engine = sa.create_engine(db_url)
        cols_up = {c["name"] for c in sa.inspect(engine).get_columns("patient_profiles")}
        assert {"sleep_hours", "daily_fruit_veg_intake", "stress_level"}.issubset(cols_up)

        alembic_command.downgrade(cfg, "006_doctor_directory_metadata")
        cols_down = {c["name"] for c in sa.inspect(engine).get_columns("patient_profiles")}
        assert "sleep_hours" not in cols_down
        assert "daily_fruit_veg_intake" not in cols_down
        assert "stress_level" not in cols_down

        alembic_command.upgrade(cfg, "head")
        cols_reup = {c["name"] for c in sa.inspect(engine).get_columns("patient_profiles")}
        assert {"sleep_hours", "daily_fruit_veg_intake", "stress_level"}.issubset(cols_reup)
        engine.dispose()
    finally:
        get_settings.cache_clear()


def test_analysis_endpoints_auth_empty_and_cross_user_isolation(client: TestClient) -> None:
    # Unauthenticated access rejected
    assert client.post("/api/v1/analysis/run").status_code == 401
    assert client.get("/api/v1/analysis/latest").status_code == 401
    assert client.get("/api/v1/analysis/history").status_code == 401

    headers_a = _register_and_auth_headers(client, "user_a_iso@medoracle.ai")
    headers_b = _register_and_auth_headers(client, "user_b_iso@medoracle.ai")

    assert client.get("/api/v1/analysis/latest", headers=headers_a).status_code == 404
    assert client.get("/api/v1/analysis/history", headers=headers_a).json() == []

    mock_graph_output: Dict[str, Any] = {
        "agent_outputs": [],
        "consensus_resolution": {"primary_condition": "Hypertension", "consensus_confidence": 75.0, "urgency_level": "moderate"},
        "reasoning_graph": {"nodes": [], "edges": [], "schema_version": "1.0.0"},
    }
    with patch("app.services.analysis_orchestrator.run_clinical_graph", return_value=mock_graph_output):
        run_a = client.post("/api/v1/analysis/run", headers=headers_a)
    assert run_a.status_code == 200
    sess_a = run_a.json()["session_id"]

    # User B sees empty latest/history and gets 403 on User A's session
    assert client.get("/api/v1/analysis/latest", headers=headers_b).status_code == 404
    assert client.get("/api/v1/analysis/history", headers=headers_b).json() == []
    assert client.get(f"/api/v1/analysis/{sess_a}/reasoning-graph", headers=headers_b).status_code == 403


def test_end_to_end_analysis_run_real_mock_llm_and_doctors_filter(
    client: TestClient, db_session: Session
) -> None:
    """Runs the REAL LangGraph pipeline (mock LLM) end-to-end and verifies synthetic doctor exclusion."""
    headers = _register_and_auth_headers(client, "real_graph@medoracle.ai")

    # Seed 1 synthetic doctor and 1 verified non-synthetic cardiologist
    db_session.add(
        Doctor(
            id="doc-synth-1",
            name="Dr. Fake Synthetic",
            specialty="Cardiology",
            specialty_normalized="cardiology",
            hospital_clinic="Test Synth",
            city="Lahore",
            area="Gulberg",
            is_verified=True,
            is_synthetic=True,
            is_active=True,
            is_available=True,
        )
    )
    db_session.add(
        Doctor(
            id="doc-real-1",
            name="Dr. Verified Cardio",
            specialty="Cardiology",
            specialty_normalized="cardiology",
            hospital_clinic="Heart Institute",
            city="Lahore",
            area="DHA",
            is_verified=True,
            is_synthetic=False,
            is_active=True,
            is_available=True,
        )
    )
    db_session.commit()

    assert client.put(
        "/api/v1/patient/profile",
        headers=headers,
        json={"date_of_birth": "1980-03-15", "gender": "male", "sleep_hours": 6.0, "stress_level": "high"},
    ).status_code == 200
    assert client.post(
        "/api/v1/symptoms/",
        headers=headers,
        json={"reported_text": "Chest pain on exertion and shortness of breath", "severity_self_rating": 7},
    ).status_code == 201
    assert client.post(
        "/api/v1/laboratory/",
        headers=headers,
        json={"test_date": "2026-12-16", "biomarkers": {"systolic_bp": 148.0, "total_cholesterol_mg_dl": 245.0}},
    ).status_code == 201

    # Real run_clinical_graph (uses mock LLM provider from test config, NOT patched graph!)
    run_res = client.post("/api/v1/analysis/run", headers=headers, json={"include_consensus": True})
    assert run_res.status_code == 200, run_res.text
    data = run_res.json()
    assert data["status"] == "completed"
    assert data["patient_assessment"] is not None
    assert data["consensus_verdict"] is not None
    assert data["reasoning_graph"] is not None
    assert data["disease_trajectory"] is not None
    assert len(data["agent_outputs"]) >= 4

    # Synthetic doctor must NEVER appear in recommendations; unresolved consensus yields no unjustified referrals
    rec_names = {d["name"] for d in data["doctor_recommendations"]}
    assert "Dr. Fake Synthetic" not in rec_names
    if data["consensus_verdict"].get("overall_outcome") in ("CONSENSUS_SUPPORTED", "CONSENSUS_PROVISIONAL"):
        assert data["recommended_specialty"] is not None

    # Verify verified non-synthetic cardiologist IS returned when consensus resolves to cardiovascular disease
    cardio_graph = {
        "agent_outputs": [],
        "consensus_resolution": {
            "overall_outcome": "CONSENSUS_SUPPORTED",
            "primary_diagnoses": ["Coronary Artery Disease"],
            "claim_resolutions": [{"final_confidence": 85.0}],
        },
        "reasoning_graph": {"nodes": [], "edges": [], "schema_version": "1.0.0"},
    }
    with patch("app.services.analysis_orchestrator.run_clinical_graph", return_value=cardio_graph):
        cardio_res = client.post("/api/v1/analysis/run", headers=headers)
    assert cardio_res.status_code == 200
    cardio_data = cardio_res.json()
    assert cardio_data["recommended_specialty"] is not None
    cardio_names = [d["name"] for d in cardio_data["doctor_recommendations"]]
    assert "Dr. Verified Cardio" in cardio_names
    assert "Dr. Fake Synthetic" not in cardio_names

    # Verify /latest and /history pagination
    latest_res = client.get("/api/v1/analysis/latest", headers=headers)
    assert latest_res.status_code == 200
    assert latest_res.json()["session_id"] == cardio_data["session_id"]

    hist_res = client.get("/api/v1/analysis/history?limit=1", headers=headers)
    assert hist_res.status_code == 200
    assert len(hist_res.json()) == 1


def test_failed_graph_does_not_leave_session_running_and_latest_reflects_failure(
    client: TestClient, db_session: Session
) -> None:
    headers = _register_and_auth_headers(client, "graph_fail@medoracle.ai")

    with patch("app.services.analysis_orchestrator.run_clinical_graph", side_effect=RuntimeError("Graph boom")):
        fail_res = client.post("/api/v1/analysis/run", headers=headers)
    assert fail_res.status_code == 500

    # Session must be marked failed, never stuck in running
    latest_res = client.get("/api/v1/analysis/latest", headers=headers)
    assert latest_res.status_code == 200
    assert latest_res.json()["status"] == "failed"
    assert "Graph boom" in (latest_res.json()["error_message"] or "")

    db_row = db_session.query(AnalysisSession).filter(AnalysisSession.id == latest_res.json()["session_id"]).first()
    assert db_row is not None
    assert db_row.status == "failed"


def test_predictor_to_graph_data_flow_and_zero_false_empty_preservation(
    client: TestClient, db_session: Session
) -> None:
    """Verify real RealtimePredictor outputs reach LangGraph and 0/False/[] values are preserved."""
    headers = _register_and_auth_headers(client, "flow_zero@medoracle.ai")

    assert client.put(
        "/api/v1/patient/profile",
        headers=headers,
        json={
            "date_of_birth": "1978-07-20",
            "gender": "female",
            "height_cm": 162.0,
            "weight_kg": 70.0,
            "sleep_hours": 5.5,
            "daily_fruit_veg_intake": False,
            "stress_level": "high",
        },
    ).status_code == 200
    assert client.post(
        "/api/v1/medical-history/",
        headers=headers,
        json={"chronic_conditions": ["hypertension"], "allergies": []},
    ).status_code == 201
    assert client.post(
        "/api/v1/symptoms/",
        headers=headers,
        json={"reported_text": "Persistent fatigue and mild dizziness", "severity_self_rating": 5},
    ).status_code == 201
    assert client.post(
        "/api/v1/laboratory/",
        headers=headers,
        json={"test_date": "2026-12-16", "biomarkers": {"systolic_bp": 138.0, "hba1c_percent": 6.1}},
    ).status_code == 201

    captured_state: Dict[str, Any] = {}

    def _spy_graph(state: Dict[str, Any], include_consensus: bool = True) -> Dict[str, Any]:
        captured_state.update(state)
        return {
            "agent_outputs": [
                {
                    "agent_role": "symptom_agent",
                    "findings": {"summary": "Mild dizziness"},
                    "confidence": 0.0,  # Valid zero
                    "reasoning_chain": [],
                    "evidence": [],
                    "challenges": [],
                }
            ],
            "consensus_resolution": {
                "overall_outcome": "CONSENSUS_SUPPORTED",
                "claim_resolutions": [{"final_confidence": 0.0, "minority_dissent": False}],
                "clinical_safety_warnings": [],
                "primary_diagnoses": ["Hypertension"],
                "has_minority_dissent": False,
            },
            "debate_transcript": {"rounds": []},  # Empty -> 0 rounds
            "reasoning_graph": {"nodes": [], "edges": [], "schema_version": "1.0.0"},
            "disease_trajectory": None,
            "counterfactuals": [],  # Valid empty list
        }

    with patch("app.services.analysis_orchestrator.run_clinical_graph", side_effect=_spy_graph):
        res = client.post("/api/v1/analysis/run", headers=headers)

    assert res.status_code == 200, res.text
    # 1. Verify Predictor -> Graph state propagation
    assert captured_state["patient_demographics"]["sleep_hours"] == 5.5
    assert captured_state["patient_demographics"]["daily_fruit_veg_intake"] is False
    assert captured_state["patient_demographics"]["stress_level"] == "high"
    assert captured_state["medical_history_data"]["chronic_conditions"] == ["hypertension"]
    assert captured_state["laboratory_data"]["hba1c_percent"] == 6.1
    assert "cardiovascular" in captured_state["ml_predictions"]
    assert "cardiovascular_risk_percent" in captured_state["clinical_scores"]

    # 2. Verify valid 0.0 / False / [] / None preservation in DB
    row = db_session.query(AnalysisSession).filter(AnalysisSession.id == res.json()["session_id"]).first()
    assert row is not None
    assert row.status == "completed"
    assert row.consensus_score == 0.0
    assert row.debate_rounds_count == 0
    assert row.has_minority_dissent is False
    assert row.counterfactuals == []
    assert row.disease_trajectory is None
    assert row.reasoning_graph_source_hash is not None
    assert row.completed_at is not None
    assert len(row.agent_outputs) == 1
    assert row.agent_outputs[0].confidence == 0.0


def test_redis_failure_does_not_fail_db_commit_and_celery_skips_completed(
    client: TestClient, db_session: Session
) -> None:
    """PostgreSQL remains authoritative if Redis fails; Celery skips already-completed session."""
    from unittest.mock import MagicMock
    from app.core.redis import RedisSessionAndDebateStore
    from app.tasks.analysis_tasks import execute_multi_agent_analysis

    headers = _register_and_auth_headers(client, "redis_pg@medoracle.ai")
    bad_redis = MagicMock(spec=RedisSessionAndDebateStore)
    bad_redis.get_session_state.return_value = None
    bad_redis.set_session_state.side_effect = RuntimeError("Redis unavailable")
    bad_redis.update_session_progress.side_effect = RuntimeError("Redis unavailable")

    mock_graph = {
        "agent_outputs": [],
        "consensus_resolution": {"primary_diagnoses": ["Low Risk"], "claim_resolutions": [{"final_confidence": 85.0}]},
        "reasoning_graph": {"nodes": [], "edges": [], "schema_version": "1.0.0"},
    }
    with (
        patch("app.services.analysis_orchestrator.RedisSessionAndDebateStore", return_value=bad_redis),
        patch("app.services.analysis_orchestrator.run_clinical_graph", return_value=mock_graph),
    ):
        res = client.post("/api/v1/analysis/run", headers=headers)

    assert res.status_code == 200
    session_id = res.json()["session_id"]
    row = db_session.query(AnalysisSession).filter(AnalysisSession.id == session_id).first()
    assert row is not None
    assert row.status == "completed"

    # Celery task must treat this completed session idempotently without re-running graph
    with patch("app.tasks.analysis_tasks.run_clinical_graph", side_effect=AssertionError("Must not re-run")):
        celery_res = execute_multi_agent_analysis(
            session_id=session_id,
            user_id=row.user_id,
            state_payload={},
            session_factory=lambda: db_session,
        )
    assert celery_res["status"] == "completed"
    assert celery_res["skipped_duplicate"] is True

