"""Integration tests for Step 16.4 Pseudonymous Debate, Safety Audit & Forecasting Oversight."""

from fastapi.testclient import TestClient

from app.core.security import create_access_token, get_password_hash
from app.database.models import (
    AgentOutput,
    AnalysisSession,
    CounterfactualScenarioRecord,
    DebateEventRecord,
    DiseaseTrajectoryForecast,
    TrajectoryOutcomeObservation,
    User,
)
from app.database.repositories import UserRepository
from app.services.admin.clinical_audit_service import mask_patient_id


def _create_user_and_token(
    db_session,
    *,
    email: str,
    full_name: str,
    role: str = "patient",
    is_admin: bool = False,
) -> tuple[User, str]:
    repo = UserRepository(db_session)
    user = repo.create(
        email=email,
        hashed_password=get_password_hash("StrongPass123!"),
        full_name=full_name,
        role=role,
        is_admin=is_admin,
        is_verified=True,
    )
    return user, create_access_token(user.id)


def test_clinical_audit_endpoints_enforce_rbac(client: TestClient, db_session):
    _, patient_token = _create_user_and_token(
        db_session,
        email="patient.audit.rbac@example.com",
        full_name="Patient Audit RBAC",
    )
    headers = {"Authorization": f"Bearer {patient_token}"}

    for path in (
        "/api/v1/admin/sessions/flagged",
        "/api/v1/admin/sessions/sess-1/audit",
        "/api/v1/admin/trajectory/calibration",
        "/api/v1/admin/counterfactuals/summary",
    ):
        assert client.get(path).status_code == 401
        assert client.get(path, headers=headers).status_code == 403


def test_flagged_sessions_and_session_audit_mask_all_patient_pii(client: TestClient, db_session):
    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.clinical@example.com",
        full_name="Clinical Admin",
        role="admin",
        is_admin=True,
    )
    patient, _ = _create_user_and_token(
        db_session,
        email="secret.patient.email@example.com",
        full_name="Secret Patient Name",
    )
    headers = {"Authorization": f"Bearer {admin_token}"}
    expected_ref = mask_patient_id(patient.id)

    flagged_sess = AnalysisSession(
        user_id=patient.id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        urgency_level="urgent",
        consensus_score=64.0,
        debate_rounds_count=2,
        has_minority_dissent=True,
        consensus_verdict={
            "patient_id": patient.id,
            "email": patient.email,
            "full_name": patient.full_name,
            "global_epistemic_doubt_score": 0.72,
            "overall_outcome": "unresolved_divergence",
            "clinical_safety_warnings": [{"code": "ACUTE_CHEST_PAIN", "severity": "high"}],
            "unresolved_issues": ["Troponin pending"],
        },
        debate_summary={
            "convergence_status": "unresolved_divergence",
            "unresolved_disagreements": ["c1"],
        },
        reasoning_graph={
            "nodes": [{"id": "n1", "label": "Chest Pain"}],
            "edges": [],
            "patient_id": patient.id,
        },
    )
    clean_sess = AnalysisSession(
        user_id=patient.id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        urgency_level="routine",
        consensus_score=95.0,
        has_minority_dissent=False,
        consensus_verdict={"global_epistemic_doubt_score": 0.1, "overall_outcome": "converged"},
    )
    db_session.add_all([flagged_sess, clean_sess])
    db_session.flush()

    db_session.add(
        AgentOutput(
            analysis_session_id=flagged_sess.id,
            agent_role="symptom_agent",
            round_number=1,
            findings="Substernal tightness with diaphoresis",
            confidence=82.0,
            confidence_delta=0.0,
            metadata_payload={"email": patient.email, "user_id": patient.id, "source": "nlp"},
        )
    )
    db_session.add(
        DebateEventRecord(
            id="evt-audit-1",
            session_id=flagged_sess.id,
            schema_version="1.0.0",
            sequence_number=1,
            event_type="contradiction_detected",
            agent_role="consensus_agent",
            round_number=2,
            status="warning",
            evidence_references=["ev1"],
            payload={"patient_id": patient.id, "full_name": patient.full_name, "severity": "high"},
            event_metadata={},
        )
    )
    db_session.commit()

    # Flagged queue excludes clean_sess and includes flagged_sess with masked patient_ref
    res_flagged = client.get("/api/v1/admin/sessions/flagged", headers=headers)
    assert res_flagged.status_code == 200
    flagged_data = res_flagged.json()
    assert flagged_data["total"] == 1
    item = flagged_data["items"][0]
    assert item["session_id"] == flagged_sess.id
    assert item["patient_ref"] == expected_ref
    assert set(item["flag_reasons"]) >= {
        "minority_dissent",
        "unresolved_divergence",
        "high_epistemic_doubt",
        "safety_warning",
    }
    raw_flagged_text = res_flagged.text
    assert patient.id not in raw_flagged_text
    assert patient.email not in raw_flagged_text
    assert patient.full_name not in raw_flagged_text

    # Session audit bundle returns full debate/graph/outputs without PII
    res_audit = client.get(f"/api/v1/admin/sessions/{flagged_sess.id}/audit", headers=headers)
    assert res_audit.status_code == 200
    audit_body = res_audit.json()
    assert audit_body["patient_ref"] == expected_ref
    assert len(audit_body["agent_outputs"]) == 1
    assert audit_body["agent_outputs"][0]["metadata_payload"] == {
        "user_id": expected_ref,
        "source": "nlp",
    }
    assert len(audit_body["debate_events"]) == 1
    assert audit_body["debate_events"][0]["payload"]["patient_id"] == expected_ref
    assert audit_body["consensus_verdict"]["patient_id"] == expected_ref
    assert "email" not in audit_body["consensus_verdict"]
    assert "full_name" not in audit_body["consensus_verdict"]

    raw_audit_text = res_audit.text
    assert patient.id not in raw_audit_text
    assert patient.email not in raw_audit_text
    assert patient.full_name not in raw_audit_text

    # Unknown session -> 404
    assert client.get("/api/v1/admin/sessions/missing-id/audit", headers=headers).status_code == 404


def test_trajectory_calibration_and_counterfactuals_summary(client: TestClient, db_session):
    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.forecast@example.com",
        full_name="Forecast Admin",
        role="admin",
        is_admin=True,
    )
    patient, _ = _create_user_and_token(
        db_session,
        email="patient.forecast.pii@example.com",
        full_name="Patient Forecast PII",
    )
    headers = {"Authorization": f"Bearer {admin_token}"}

    fc1 = DiseaseTrajectoryForecast(
        id="fc-1",
        user_id=patient.id,
        model_version="traj_v1",
        model_type="heuristic_markov",
        disease_domain="cardiovascular",
        overall_direction="worsening",
        current_risk_percent=30.0,
        epistemic_doubt_score=0.2,
        forecast_payload={"horizons": [{"horizon_days": 30, "projected_risk_percent": 32.0}]},
    )
    fc2 = DiseaseTrajectoryForecast(
        id="fc-2",
        user_id=patient.id,
        model_version="traj_v1",
        model_type="heuristic_markov",
        disease_domain="diabetes",
        overall_direction="stable",
        current_risk_percent=20.0,
        epistemic_doubt_score=0.4,
        forecast_payload={"horizons": [{"horizon_days": 30, "projected_risk_percent": 20.0}]},
    )
    db_session.add_all([fc1, fc2])
    db_session.flush()

    obs1 = TrajectoryOutcomeObservation(
        forecast_id=fc1.id,
        user_id=patient.id,
        actual_outcome_label=1,
        observed_risk_percent=25.0,
    )
    obs2 = TrajectoryOutcomeObservation(
        forecast_id=fc2.id,
        user_id=patient.id,
        actual_outcome_label=0,
        observed_risk_percent=25.0,
    )
    db_session.add_all([obs1, obs2])

    cf1 = CounterfactualScenarioRecord(
        id="cf-1",
        user_id=patient.id,
        baseline_forecast_id=fc1.id,
        disease_domain="cardiovascular",
        status="partial_unsupported",
        model_version="cf_v1",
        epistemic_doubt_score=0.35,
        interventions_input=[
            {"intervention_type": "smoking_cessation"},
            {"intervention_type": "herbal_supplement"},
        ],
        scenario_payload={
            "is_clinically_validated": False,
            "preserved_safety_warnings": [{"code": "HIGH_RISK"}],
            "interventions_evaluated": [
                {"intervention_type": "smoking_cessation", "supported": True, "status": "applied"},
                {"intervention_type": "herbal_supplement", "supported": False, "status": "unsupported"},
            ],
        },
    )
    db_session.add(cf1)
    db_session.commit()

    res_cal = client.get("/api/v1/admin/trajectory/calibration", headers=headers)
    assert res_cal.status_code == 200
    cal = res_cal.json()
    assert cal["total_forecasts"] == 2
    assert cal["forecasts_with_observations"] == 2
    assert cal["total_observations"] == 2
    assert cal["paired_risk_observations"] == 2
    assert cal["mean_predicted_risk_percent"] == 25.0
    assert cal["mean_observed_risk_percent"] == 25.0
    assert cal["mean_absolute_error_percent"] == 5.0
    assert cal["signed_bias_percent"] == 0.0
    assert cal["positive_outcome_rate"] == 0.5
    assert cal["is_clinically_validated"] is False
    assert len(cal["by_domain"]) == 2
    assert patient.email not in res_cal.text
    assert patient.id not in res_cal.text

    res_cf = client.get("/api/v1/admin/counterfactuals/summary", headers=headers)
    assert res_cf.status_code == 200
    cf = res_cf.json()
    assert cf["total_scenarios"] == 1
    assert cf["is_clinically_validated"] is False
    assert cf["status_breakdown"] == {"partial_unsupported": 1}
    assert cf["domain_breakdown"] == {"cardiovascular": 1}
    assert cf["intervention_counts"] == {"herbal_supplement": 1, "smoking_cessation": 1}
    assert cf["unsupported_intervention_counts"] == {"herbal_supplement": 1}
    assert cf["scenarios_with_safety_warnings"] == 1
    assert cf["total_preserved_safety_warnings"] == 1
    assert patient.email not in res_cf.text
    assert patient.id not in res_cf.text
