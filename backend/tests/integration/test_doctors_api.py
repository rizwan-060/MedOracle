"""Integration tests for Step 14.2 GET /api/v1/doctors/recommendations."""

from __future__ import annotations

from app.core.security import create_access_token, get_password_hash
from app.database.models import AnalysisSession, User
from app.database.repositories import DoctorRepository
from app.doctors.recommendations import EMERGENCY_CARE_WARNING, MANDATORY_DISCLAIMER


def _create_user_headers(db_session, email: str):
    user = User(
        email=email,
        hashed_password=get_password_hash("StrongPass123!"),
        full_name="Doctor API User",
        is_active=True,
    )
    db_session.add(user)
    db_session.commit()
    db_session.refresh(user)
    token = create_access_token(subject=user.id)
    return user, {"Authorization": f"Bearer {token}"}


def _create_session(db_session, user_id: str, verdict: dict | None, urgency: str = "moderate"):
    sess = AnalysisSession(
        user_id=user_id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        urgency_level=urgency,
        consensus_verdict=verdict,
    )
    db_session.add(sess)
    db_session.commit()
    db_session.refresh(sess)
    return sess


def test_recommendations_requires_auth(client):
    res = client.get("/api/v1/doctors/recommendations")
    assert res.status_code == 401


def test_recommendations_success_and_no_synthetic_leakage(client, db_session):
    user_a, headers_a = _create_user_headers(db_session, "doc_a@example.com")
    sess = _create_session(
        db_session,
        user_a.id,
        verdict={
            "overall_outcome": "strong_consensus",
            "primary_diagnoses": ["coronary_artery_disease"],
            "global_epistemic_doubt_score": 0.1,
        },
        urgency="urgent",
    )

    repo = DoctorRepository(db_session)
    repo.create(
        id="doc-api-verified",
        name="Dr. Verified Cardio",
        specialty="Cardiology",
        hospital_clinic="Verified Heart Center",
        city="Lahore",
        area="Gulberg",
        latitude=31.5120,
        longitude=74.3487,
        rating=4.8,
        rating_count=30,
        is_active=True,
        is_verified=True,
        is_synthetic=False,
        is_available=True,
    )
    repo.create(
        id="doc-api-synthetic",
        name="Dr. Synthetic Cardio",
        specialty="Cardiology",
        hospital_clinic="Synthetic Heart Center",
        city="Lahore",
        area="Gulberg",
        latitude=31.5120,
        longitude=74.3487,
        rating=5.0,
        rating_count=100,
        is_active=True,
        is_verified=True,
        is_synthetic=True,
        is_available=True,
    )

    res = client.get(
        f"/api/v1/doctors/recommendations?session_id={sess.id}&lat=31.5120&lng=74.3487&radius_km=10",
        headers=headers_a,
    )
    assert res.status_code == 200
    body = res.json()
    assert body["session_id"] == sess.id
    assert body["specialty"] == "Cardiology"
    assert body["urgency"] == "urgent"
    assert body["disclaimer"] == MANDATORY_DISCLAIMER
    assert body["total_eligible"] == 1
    assert body["matched_before_radius_filter"] == 1
    assert body["total_matched_in_scope"] == 1
    assert body["returned_count"] == 1
    assert [d["id"] for d in body["doctors"]] == ["doc-api-verified"]
    assert body["doctors"][0]["distance_km"] == 0.0
    assert len(body["doctors"][0]["match_reasons"]) >= 1


def test_recommendations_emergency_warning_and_empty_verified_directory(client, db_session):
    user_a, headers_a = _create_user_headers(db_session, "doc_emg@example.com")
    sess = _create_session(
        db_session,
        user_a.id,
        verdict={
            "overall_outcome": "strong_consensus",
            "primary_diagnoses": ["diabetic_ketoacidosis"],
            "safety_critical_diagnoses": ["DKA"],
            "clinical_safety_warnings": [{"condition_name": "DKA", "level": "emergent"}],
        },
        urgency="emergent",
    )

    # Seed only synthetic endocrinologist -> must NOT fall back to synthetic
    DoctorRepository(db_session).create(
        id="doc-api-endo-syn",
        name="Dr. Endo Synthetic",
        specialty="Endocrinology",
        hospital_clinic="Synthetic Endo",
        city="Lahore",
        area="Gulberg",
        is_active=True,
        is_verified=True,
        is_synthetic=True,
        is_available=True,
    )

    res = client.get("/api/v1/doctors/recommendations", headers=headers_a)
    assert res.status_code == 200
    body = res.json()
    assert body["session_id"] == sess.id
    assert body["urgency"] == "emergent"
    assert body["is_emergency"] is True
    assert body["emergency_warning"] == EMERGENCY_CARE_WARNING
    assert body["total_eligible"] == 0
    assert body["doctors"] == []
    assert body["disclaimer"] == MANDATORY_DISCLAIMER


def test_recommendations_tenant_isolation_and_validation_errors(client, db_session):
    user_a, headers_a = _create_user_headers(db_session, "doc_owner@example.com")
    _, headers_b = _create_user_headers(db_session, "doc_other@example.com")

    sess_a = _create_session(
        db_session,
        user_a.id,
        verdict={"overall_outcome": "strong_consensus", "primary_diagnoses": ["hypertension"]},
    )
    sess_no_verdict = _create_session(db_session, user_a.id, verdict=None)

    # Cross-tenant access and nonexistent session ID must return identical 403 response (no enumeration)
    res_forbidden = client.get(
        f"/api/v1/doctors/recommendations?session_id={sess_a.id}",
        headers=headers_b,
    )
    res_nonexistent = client.get(
        "/api/v1/doctors/recommendations?session_id=nonexistent-session-999999",
        headers=headers_b,
    )
    assert res_forbidden.status_code == 403
    assert res_nonexistent.status_code == 403
    body_forbidden = {k: v for k, v in res_forbidden.json().items() if k != "timestamp"}
    body_nonexistent = {k: v for k, v in res_nonexistent.json().items() if k != "timestamp"}
    assert body_forbidden == body_nonexistent

    # User B has no completed consensus session -> 404
    res_missing_ctx = client.get("/api/v1/doctors/recommendations", headers=headers_b)
    assert res_missing_ctx.status_code == 404

    # Session without consensus verdict -> 422
    res_no_verdict = client.get(
        f"/api/v1/doctors/recommendations?session_id={sess_no_verdict.id}",
        headers=headers_a,
    )
    assert res_no_verdict.status_code == 422

    # Partial coordinates -> 422
    assert (
        client.get(
            f"/api/v1/doctors/recommendations?session_id={sess_a.id}&lat=31.5",
            headers=headers_a,
        ).status_code
        == 422
    )
    # Invalid lat/lng, radius, limit -> 422
    assert (
        client.get(
            f"/api/v1/doctors/recommendations?session_id={sess_a.id}&lat=95.0&lng=74.0",
            headers=headers_a,
        ).status_code
        == 422
    )
    assert (
        client.get(
            f"/api/v1/doctors/recommendations?session_id={sess_a.id}&radius_km=0",
            headers=headers_a,
        ).status_code
        == 422
    )
    assert (
        client.get(
            f"/api/v1/doctors/recommendations?session_id={sess_a.id}&limit=100",
            headers=headers_a,
        ).status_code
        == 422
    )

