"""Integration tests for PatientProfile habit fields and /api/v1/analysis/{run,latest,history}."""

from __future__ import annotations

from typing import Any, Dict
from unittest.mock import patch

from fastapi.testclient import TestClient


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


def test_patient_profile_habit_fields_round_trip(client: TestClient) -> None:
    headers = _register_and_auth_headers(client, "habits_rt@medoracle.ai")

    put_res = client.put(
        "/api/v1/patient/profile",
        headers=headers,
        json={
            "gender": "female",
            "height_cm": 165.0,
            "weight_kg": 62.0,
            "sleep_hours": 7.5,
            "daily_fruit_veg_intake": True,
            "stress_level": "moderate",
        },
    )
    assert put_res.status_code == 200, put_res.text
    body = put_res.json()
    assert body["sleep_hours"] == 7.5
    assert body["daily_fruit_veg_intake"] is True
    assert body["stress_level"] == "moderate"

    get_res = client.get("/api/v1/patient/profile", headers=headers)
    assert get_res.status_code == 200
    assert get_res.json()["stress_level"] == "moderate"

    bad_res = client.put(
        "/api/v1/patient/profile",
        headers=headers,
        json={"sleep_hours": 30.0},
    )
    assert bad_res.status_code == 422


def test_end_to_end_analysis_run_latest_and_history(client: TestClient) -> None:
    headers = _register_and_auth_headers(client, "analysis_run@medoracle.ai")

    # Seed patient context
    assert client.put(
        "/api/v1/patient/profile",
        headers=headers,
        json={"date_of_birth": "1982-05-10", "gender": "male", "sleep_hours": 6.0, "stress_level": "high"},
    ).status_code == 200
    assert client.post(
        "/api/v1/symptoms/",
        headers=headers,
        json={"reported_text": "Chest tightness on exertion and fatigue", "severity_self_rating": 6},
    ).status_code == 201
    assert client.post(
        "/api/v1/laboratory/",
        headers=headers,
        json={
            "test_date": "2026-12-16",
            "biomarkers": {"systolic_bp": 142.0, "total_cholesterol_mg_dl": 235.0},
        },
    ).status_code == 201

    mock_graph_output: Dict[str, Any] = {
        "agent_outputs": [
            {
                "agent_role": "symptom_agent",
                "findings": {"summary": "Exertional chest tightness"},
                "confidence": 80.0,
                "reasoning_chain": ["step 1"],
                "evidence": ["chest tightness"],
                "challenges": [],
            }
        ],
        "consensus_resolution": {
            "primary_condition": "Elevated Cardiovascular Risk",
            "consensus_confidence": 78.5,
            "urgency_level": "urgent",
            "has_minority_dissent": False,
        },
        "contradiction_result": {"has_contradictions": False},
        "debate_transcript": {"rounds": [{"round": 1}]},
        "recalibration_result": {"adjusted": False},
        "reasoning_graph": {"nodes": [], "edges": [], "schema_version": "1.0.0"},
        "disease_trajectory": {"overall_direction": "stable"},
        "counterfactuals": [{"scenario_id": "cf-1"}],
    }

    with patch("app.services.analysis_orchestrator.run_clinical_graph", return_value=mock_graph_output):
        run_res = client.post("/api/v1/analysis/run", headers=headers, json={"include_consensus": True})

    assert run_res.status_code == 200, run_res.text
    data = run_res.json()
    assert data["status"] == "completed"
    assert data["urgency_level"] == "urgent"
    assert data["consensus_score"] == 78.5
    assert data["consensus_verdict"]["primary_condition"] == "Elevated Cardiovascular Risk"
    assert data["patient_assessment"] is not None
    assert len(data["agent_outputs"]) == 1

    latest_res = client.get("/api/v1/analysis/latest", headers=headers)
    assert latest_res.status_code == 200
    assert latest_res.json()["session_id"] == data["session_id"]

    hist_res = client.get("/api/v1/analysis/history", headers=headers)
    assert hist_res.status_code == 200
    hist = hist_res.json()
    assert len(hist) >= 1
    assert hist[0]["session_id"] == data["session_id"]
    assert hist[0]["primary_condition"] == "Elevated Cardiovascular Risk"
