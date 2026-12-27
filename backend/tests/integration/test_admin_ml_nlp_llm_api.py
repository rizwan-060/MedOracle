"""Integration tests for Step 16.5 ML Registry, NLP Ontology & LLM Telemetry."""

from pathlib import Path

from fastapi.testclient import TestClient

from app.core.security import create_access_token, get_password_hash
from app.database.models import DiagnosticFeedback, TrainedModel, User
from app.database.repositories import AdminAuditLogRepository, UserRepository
from app.ml.feedback.buffer import FeedbackBuffer
from app.ml.feedback.retrainer import ContinuousRetrainer, RetrainingResult
from app.ml.inference.ontology_manager import DynamicOntologyManager, UnmappedPhraseBuffer
from app.services.llm_service import (
    LLMProviderError,
    LLMRateLimitError,
    LLMService,
    MockLLMProvider,
    get_llm_telemetry_tracker,
)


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


def test_ml_nlp_llm_endpoints_enforce_rbac(client: TestClient, db_session):
    _, patient_token = _create_user_and_token(
        db_session,
        email="patient.ml@example.com",
        full_name="Patient ML",
    )
    headers = {"Authorization": f"Bearer {patient_token}"}

    for method, path, payload in (
        ("get", "/api/v1/admin/ml/models", None),
        ("post", "/api/v1/admin/ml/models/m1/activate", None),
        ("post", "/api/v1/admin/ml/retrain", {"target_disease": "all", "dry_run": True}),
        ("get", "/api/v1/admin/nlp/unmapped-phrases", None),
        ("post", "/api/v1/admin/nlp/synonyms/approve", {"phrase": "tummy ache", "action": "reject"}),
        ("get", "/api/v1/admin/telemetry/llm", None),
    ):
        kwargs_unauth = {"json": payload} if payload is not None else {}
        kwargs_auth = {"headers": headers, **kwargs_unauth}
        assert getattr(client, method)(path, **kwargs_unauth).status_code == 401
        assert getattr(client, method)(path, **kwargs_auth).status_code == 403


def test_ml_models_activate_and_retrain_with_audit_logs(client: TestClient, db_session, tmp_path: Path, monkeypatch):
    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.ml@example.com",
        full_name="ML Admin",
        role="admin",
        is_admin=True,
    )
    patient, _ = _create_user_and_token(
        db_session,
        email="patient.fb.secret@example.com",
        full_name="Secret FB Patient",
    )
    headers = {"Authorization": f"Bearer {admin_token}"}

    m1 = TrainedModel(
        id="model-cardio-v1",
        name="cardiovascular_risk_v1",
        version="1.0.0",
        target_disease="cardiovascular",
        algorithm="GradientBoostingClassifier",
        dataset_source="uci_heart",
        artifact_path="models/saved/cardiovascular_risk_v1.joblib",
        metrics={"roc_auc": 0.91},
        feature_names=["age", "chol"],
        is_active=True,
    )
    m2 = TrainedModel(
        id="model-cardio-v2",
        name="cardiovascular_risk_v1",
        version="1.1.0",
        target_disease="cardiovascular",
        algorithm="GradientBoostingClassifier",
        dataset_source="uci_heart+feedback",
        artifact_path="models/saved/cardiovascular_risk_v1_1.1.0.joblib",
        metrics={"roc_auc": 0.94},
        feature_names=["age", "chol"],
        is_active=False,
    )
    fb = DiagnosticFeedback(
        id="fb-1",
        user_id=patient.id,
        target_disease="cardio",
        features={"age": 55},
        ground_truth_label="1",
        predicted_label="0",
        confidence_at_prediction=0.45,
        clinician_notes="Confirmed CAD",
        is_used_for_retraining=False,
    )
    db_session.add_all([m1, m2, fb])
    db_session.commit()

    # List models & feedback queue (must mask patient identity)
    res_list = client.get("/api/v1/admin/ml/models", headers=headers)
    assert res_list.status_code == 200
    body = res_list.json()
    assert len(body["models"]) == 2
    assert body["feedback_total"] == 1
    assert body["pending_feedback_count"] == 1
    assert body["feedback_queue"][0]["patient_ref"].startswith("pt_")
    assert patient.id not in res_list.text
    assert patient.email not in res_list.text

    # Activate m2 -> deactivates m1
    res_act = client.post(f"/api/v1/admin/ml/models/{m2.id}/activate", headers=headers)
    assert res_act.status_code == 200
    assert res_act.json()["model"]["is_active"] is True
    assert res_act.json()["audit_log_id"]
    db_session.expire_all()
    assert db_session.get(TrainedModel, m1.id).is_active is False
    assert db_session.get(TrainedModel, m2.id).is_active is True

    # Unknown model -> 404
    assert client.post("/api/v1/admin/ml/models/missing/activate", headers=headers).status_code == 404

    # Mocked safe retraining trigger
    buf = FeedbackBuffer(base_dir=tmp_path / "feedback")
    retrainer = ContinuousRetrainer(buffer=buf, models_dir=tmp_path / "models")
    monkeypatch.setattr(
        retrainer,
        "retrain_model",
        lambda target_disease, min_samples=1, db_session=None: RetrainingResult(
            target_disease=target_disease,
            success=True,
            promoted=True,
            message="Promoted in test",
            samples_used=5,
            new_version="1.2.0",
        ),
    )
    monkeypatch.setattr("app.services.admin.ml_telemetry_service.ContinuousRetrainer", lambda: retrainer)

    res_retrain = client.post(
        "/api/v1/admin/ml/retrain",
        json={"target_disease": "cardiovascular", "min_samples": 1, "dry_run": False},
        headers=headers,
    )
    assert res_retrain.status_code == 200
    ret_body = res_retrain.json()
    assert ret_body["results"][0]["target_disease"] == "cardio"
    assert ret_body["results"][0]["status"] == "promoted"
    assert ret_body["results"][0]["new_version"] == "1.2.0"

    logs, _ = AdminAuditLogRepository(db_session).list_logs()
    assert {"ml.model_activate", "ml.retrain"}.issubset({log.action for log in logs})


def test_nlp_unmapped_phrases_and_approve_reject_with_audit_log(
    client: TestClient, db_session, tmp_path: Path, monkeypatch
):
    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.nlp@example.com",
        full_name="NLP Admin",
        role="admin",
        is_admin=True,
    )
    headers = {"Authorization": f"Bearer {admin_token}"}

    ont = DynamicOntologyManager(persistence_file=tmp_path / "dynamic_ontology.json")
    buf = UnmappedPhraseBuffer(
        persistence_file=tmp_path / "unmapped_phrases.json",
        ontology_manager=ont,
    )
    buf.record_unmapped_phrase("chest heaviness", reference_lexicon={"chest tightness": "chest_pain"})
    buf.record_unmapped_phrase("bogus noise phrase")

    monkeypatch.setattr(DynamicOntologyManager, "get_instance", classmethod(lambda cls, *a, **kw: ont))
    monkeypatch.setattr(UnmappedPhraseBuffer, "get_instance", classmethod(lambda cls, *a, **kw: buf))

    res_list = client.get("/api/v1/admin/nlp/unmapped-phrases", headers=headers)
    assert res_list.status_code == 200
    assert res_list.json()["total_unmapped"] == 2

    # Approve 'chest heaviness' -> 'chest_pain'
    res_approve = client.post(
        "/api/v1/admin/nlp/synonyms/approve",
        json={
            "phrase": "chest heaviness",
            "action": "approve",
            "canonical_symptom": "chest_pain",
            "clinical_notes": "Patient phrasing for angina",
        },
        headers=headers,
    )
    assert res_approve.status_code == 200
    app_data = res_approve.json()
    assert app_data["status"] == "approved"
    assert app_data["total_dynamic_synonyms"] == 1
    assert ont.get_synonyms()["chest heaviness"] == "chest_pain"

    # Reject 'bogus noise phrase'
    res_reject = client.post(
        "/api/v1/admin/nlp/synonyms/approve",
        json={"phrase": "bogus noise phrase", "action": "reject"},
        headers=headers,
    )
    assert res_reject.status_code == 200
    assert res_reject.json()["status"] == "rejected"
    assert len(buf.list_unmapped_phrases()) == 0

    logs, _ = AdminAuditLogRepository(db_session).list_logs()
    assert {"nlp.synonym_approve", "nlp.synonym_reject"}.issubset({log.action for log in logs})


def test_llm_telemetry_tracks_calls_errors_rate_limits_and_fallbacks(client: TestClient, db_session, monkeypatch):
    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.llm@example.com",
        full_name="LLM Admin",
        role="admin",
        is_admin=True,
    )
    headers = {"Authorization": f"Bearer {admin_token}"}

    tracker = get_llm_telemetry_tracker()
    tracker.reset()

    class FailingGroq:
        provider_name = "groq"

        def is_available(self) -> bool:
            return True

        def generate_text(self, **kwargs):
            raise LLMRateLimitError("groq", "429 rate limited", status_code=429)

    class UnavailableGemini:
        provider_name = "gemini"

        def is_available(self) -> bool:
            return False

    service = LLMService(
        groq_provider=FailingGroq(),
        gemini_provider=UnavailableGemini(),
        mock_provider=MockLLMProvider(simulated_latency_ms=0.0),
    )
    monkeypatch.setattr(service.settings, "llm_provider", "groq")
    monkeypatch.setattr(service.settings, "llm_max_retries", 0)
    monkeypatch.setattr(service.settings, "app_env", "development")

    # Trigger failover from Groq (rate limit) -> Gemini (if unavailable skipped) -> Mock fallback
    resp = service.generate_text("Evaluate chest pain", use_cache=False)
    assert resp.provider == "mock"

    monkeypatch.setattr("app.services.admin.ml_telemetry_service.get_llm_service", lambda: service)

    res = client.get("/api/v1/admin/telemetry/llm", headers=headers)
    assert res.status_code == 200
    body = res.json()
    assert body["total_requests"] >= 2
    assert body["total_errors"] >= 1
    assert body["rate_limit_count"] >= 1
    assert body["fallback_count"] >= 1
    assert body["providers"]["groq"]["rate_limits"] >= 1
    assert body["providers"]["mock"]["requests"] >= 1
