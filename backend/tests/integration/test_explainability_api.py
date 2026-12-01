"""Integration tests for Step 13.1 Explainability & Reasoning Graph API endpoints."""

from app.core.security import create_access_token, get_password_hash
from app.database.models import AnalysisSession, PatientProfile, User


def _seed_user_and_session(db_session, email: str, session_id: str):
    user = User(
        email=email,
        hashed_password=get_password_hash("StrongPass123!"),
        full_name="Test Patient",
        is_active=True,
    )
    db_session.add(user)
    db_session.commit()
    db_session.refresh(user)

    profile = PatientProfile(user_id=user.id, gender="male")
    db_session.add(profile)
    db_session.commit()

    sess = AnalysisSession(
        id=session_id,
        user_id=user.id,
        status="completed",
        current_phase="consensus_resolution_completed",
        progress_percent=100,
        consensus_verdict={
            "primary_risk_category": "cardiovascular",
            "overall_urgency": "moderate",
            "consensus_confidence": 76.0,
            "consensus_summary": "Moderate cardiovascular risk; lifestyle and lipid follow-up advised.",
        },
        debate_summary={
            "contradiction_result": {"contradictions": []},
            "recalibration_result": {"global_epistemic_doubt_score": 0.15, "recalibrated_claims": []},
        },
    )
    db_session.add(sess)
    db_session.commit()
    token = create_access_token(subject=user.id)
    return user, sess, token


def test_explainability_export_endpoint_requires_auth_and_returns_graph(client):
    """Verify POST /api/v1/analysis/explainability/export enforces auth and returns valid DAG."""
    payload = {
        "session_id": "sess-api-exp-1",
        "agent_outputs": [
            {
                "agent_role": "Symptom Specialist",
                "findings": "Shortness of breath on exertion.",
                "confidence": 78.0,
                "evidence": ["dyspnea"],
            }
        ],
        "consensus_resolution": {
            "primary_risk_category": "cardiovascular",
            "overall_urgency": "moderate",
            "consensus_confidence": 75.0,
            "consensus_summary": "Clinical evaluation recommended.",
        },
    }
    unauth = client.post("/api/v1/analysis/explainability/export", json=payload)
    assert unauth.status_code == 401

    # Register & login a user
    client.post(
        "/api/v1/auth/register",
        json={"email": "exp_owner@example.com", "password": "Password123!", "full_name": "Exp Owner"},
    )
    login_res = client.post(
        "/api/v1/auth/login",
        json={"email": "exp_owner@example.com", "password": "Password123!"},
    )
    token = login_res.json()["access_token"]

    res = client.post(
        "/api/v1/analysis/explainability/export",
        json=payload,
        headers={"Authorization": f"Bearer {token}"},
    )
    assert res.status_code == 200
    body = res.json()
    assert body["status"] == "success"
    rg = body["reasoning_graph"]
    assert rg["root_node_id"] == "consensus:verdict"
    assert any(n["type"] == "symptom" for n in rg["nodes"])
    assert any(n["type"] == "consensus" for n in rg["nodes"])


def test_session_reasoning_graph_tenant_isolation_and_persistence(client, db_session):
    """Verify GET /api/v1/analysis/{id}/reasoning-graph enforces ownership and caches graph."""
    owner, sess, owner_token = _seed_user_and_session(db_session, "rg_owner@example.com", "sess-rg-1")
    _, _, other_token = _seed_user_and_session(db_session, "rg_other@example.com", "sess-rg-2")

    # Cross-tenant access and guessed ID return uniform 403
    res_other = client.get(
        f"/api/v1/analysis/{sess.id}/reasoning-graph",
        headers={"Authorization": f"Bearer {other_token}"},
    )
    res_guessed = client.get(
        "/api/v1/analysis/nonexistent-session-999/reasoning-graph",
        headers={"Authorization": f"Bearer {other_token}"},
    )
    assert res_other.status_code == 403
    assert res_guessed.status_code == 403
    assert res_other.json()["detail"] == res_guessed.json()["detail"]

    # Owner retrieves and persists reasoning_graph
    res_ok = client.get(
        f"/api/v1/analysis/{sess.id}/reasoning-graph",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert res_ok.status_code == 200
    data = res_ok.json()
    assert data["session_id"] == sess.id
    assert data["root_node_id"] == "consensus:verdict"
    assert data["epistemic_doubt_score"] == 0.15

    db_session.refresh(sess)
    assert isinstance(sess.reasoning_graph, dict)
    assert sess.reasoning_graph["root_node_id"] == "consensus:verdict"
