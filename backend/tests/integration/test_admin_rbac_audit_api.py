"""Integration and unit tests for Step 16.1 Admin RBAC, Audit Logging & Overview."""

from datetime import datetime, timedelta, timezone
from pathlib import Path

from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, inspect

from app.core.security import create_access_token, get_password_hash
from app.database.models import AnalysisSession, User
from app.database.repositories import AdminAuditLogRepository, UserRepository
from app.services.admin.audit_service import record_admin_action, sanitize_audit_details
from scripts.create_admin import provision_admin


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
    token = create_access_token(user.id)
    return user, token


def test_admin_endpoints_reject_missing_and_invalid_tokens(client: TestClient):
    for path in ("/api/v1/admin/overview", "/api/v1/admin/audit-logs"):
        res_missing = client.get(path)
        assert res_missing.status_code == 401

        res_invalid = client.get(path, headers={"Authorization": "Bearer invalid.jwt.token"})
        assert res_invalid.status_code == 401


def test_admin_endpoints_reject_non_admin_user_with_403(client: TestClient, db_session):
    _, patient_token = _create_user_and_token(
        db_session,
        email="patient.rbac@example.com",
        full_name="Patient User",
        role="patient",
        is_admin=False,
    )
    headers = {"Authorization": f"Bearer {patient_token}"}

    res_overview = client.get("/api/v1/admin/overview", headers=headers)
    assert res_overview.status_code == 403

    res_logs = client.get("/api/v1/admin/audit-logs", headers=headers)
    assert res_logs.status_code == 403


def test_registered_user_defaults_to_non_admin(client: TestClient):
    res = client.post(
        "/api/v1/auth/register",
        json={
            "email": "new.patient@example.com",
            "password": "StrongPassword123!",
            "full_name": "New Patient",
        },
    )
    assert res.status_code == 201
    data = res.json()
    assert data["role"] == "patient"
    assert data["is_admin"] is False


def test_admin_overview_returns_health_counts_and_recent_logs(client: TestClient, db_session):
    from app.services.llm_service import get_llm_telemetry_tracker

    get_llm_telemetry_tracker().reset()
    admin, admin_token = _create_user_and_token(
        db_session,
        email="admin.overview@example.com",
        full_name="Admin User",
        role="admin",
        is_admin=True,
    )
    patient, _ = _create_user_and_token(
        db_session,
        email="patient.sessions@example.com",
        full_name="Session Patient",
    )

    now = datetime.now(timezone.utc)
    # 1 active fresh running session
    s_active = AnalysisSession(
        user_id=patient.id,
        status="running",
        current_phase="agent_analysis",
        progress_percent=40,
        updated_at=now,
    )
    # 1 stuck running session (older than 15m)
    s_stuck = AnalysisSession(
        user_id=patient.id,
        status="running",
        current_phase="consensus_debate",
        progress_percent=65,
        updated_at=now - timedelta(minutes=30),
    )
    # 1 completed flagged session (has_minority_dissent=True)
    s_flagged = AnalysisSession(
        user_id=patient.id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        has_minority_dissent=True,
        updated_at=now,
    )
    db_session.add_all([s_active, s_stuck, s_flagged])
    db_session.commit()

    record_admin_action(
        db_session,
        admin_user_id=admin.id,
        action="system.check",
        target_type="system",
        target_id="api",
        details={"note": "baseline", "email": "leak@example.com", "password": "secret"},
        outcome="success",
    )

    res = client.get(
        "/api/v1/admin/overview",
        headers={"Authorization": f"Bearer {admin_token}"},
    )
    assert res.status_code == 200
    body = res.json()
    assert body["api_status"] == "healthy"
    assert body["db_status"] == "healthy"
    assert isinstance(body["redis_status"], str)
    assert isinstance(body["celery_status"], str)
    assert body["active_sessions"] == 2
    assert body["stuck_sessions"] == 1
    assert body["flagged_sessions"] == 1
    assert body["llm_error_rate"] == 0.0
    assert len(body["recent_audit_logs"]) == 1
    log_item = body["recent_audit_logs"][0]
    assert log_item["action"] == "system.check"
    assert "email" not in log_item["details"]
    assert "password" not in log_item["details"]


def test_admin_audit_logs_filtering_pagination_and_csv_export(client: TestClient, db_session):
    admin, admin_token = _create_user_and_token(
        db_session,
        email="admin.logs@example.com",
        full_name="Audit Admin",
        role="admin",
        is_admin=True,
    )
    headers = {"Authorization": f"Bearer {admin_token}"}

    record_admin_action(
        db_session,
        admin_user_id=admin.id,
        action="cache.flush",
        target_type="cache",
        target_id="medoracle:db:*",
        details={"keys_deleted": 3},
        outcome="success",
    )
    record_admin_action(
        db_session,
        admin_user_id=admin.id,
        action="doctor.verify",
        target_type="doctor",
        target_id="doc-123",
        details={"note": "=HYPERLINK(\"http://evil\")", "full_name": "Secret Patient"},
        outcome="success",
    )

    # Filter by action
    res_filtered = client.get(
        "/api/v1/admin/audit-logs",
        params={"action": "doctor.verify"},
        headers=headers,
    )
    assert res_filtered.status_code == 200
    filtered_data = res_filtered.json()
    assert filtered_data["total"] == 1
    assert filtered_data["items"][0]["target_id"] == "doc-123"
    assert "full_name" not in filtered_data["items"][0]["details"]

    # Pagination
    res_page = client.get(
        "/api/v1/admin/audit-logs",
        params={"limit": 1, "offset": 0},
        headers=headers,
    )
    assert res_page.status_code == 200
    page_data = res_page.json()
    assert page_data["total"] == 2
    assert len(page_data["items"]) == 1
    assert page_data["has_more"] is True

    # CSV export
    res_csv = client.get(
        "/api/v1/admin/audit-logs",
        params={"format": "csv"},
        headers=headers,
    )
    assert res_csv.status_code == 200
    assert res_csv.headers["content-type"].startswith("text/csv")
    assert "attachment; filename=\"admin_audit_logs.csv\"" in res_csv.headers["content-disposition"]
    assert "doctor.verify" in res_csv.text
    assert "Secret Patient" not in res_csv.text


def test_audit_repository_is_append_only_and_sanitizer_strips_pii():
    assert not hasattr(AdminAuditLogRepository, "update")
    assert not hasattr(AdminAuditLogRepository, "delete")

    sanitized = sanitize_audit_details(
        {
            "email": "patient@example.com",
            "full_name": "Hidden Name",
            "nested": {"token": "abc", "count": 5},
        }
    )
    assert sanitized == {"nested": {"count": 5}}


def test_cli_provision_admin_creates_and_promotes(monkeypatch, db_session):
    monkeypatch.setattr("scripts.create_admin.SessionLocal", lambda: db_session)
    # Prevent provision_admin from closing the shared fixture session
    monkeypatch.setattr(db_session, "close", lambda: None)

    msg1 = provision_admin("cli.admin@example.com", "AdminPass123!", "CLI Admin")
    assert "Created new admin user" in msg1

    user = UserRepository(db_session).get_by_email("cli.admin@example.com")
    assert user is not None
    assert user.is_admin is True
    assert user.role == "admin"

    # Promote an existing patient account
    patient = UserRepository(db_session).create(
        email="promote.me@example.com",
        hashed_password=get_password_hash("UserPass123!"),
        full_name="Promote Me",
    )
    assert patient.is_admin is False

    msg2 = provision_admin("promote.me@example.com", "NewAdminPass123!", "Promoted Admin")
    assert "Promoted existing user" in msg2
    promoted = UserRepository(db_session).get_by_email("promote.me@example.com")
    assert promoted is not None
    assert promoted.is_admin is True
    assert promoted.role == "admin"


def test_alembic_008_upgrades_cleanly_on_sqlite(tmp_path: Path, monkeypatch):
    db_file = tmp_path / "alembic_008_test.sqlite3"
    sqlite_url = f"sqlite:///{db_file.as_posix()}"

    backend_dir = Path(__file__).resolve().parents[2]
    alembic_cfg = Config(str(backend_dir / "alembic.ini"))
    alembic_cfg.set_main_option("script_location", str(backend_dir / "migrations"))

    from app.core.config import get_settings

    monkeypatch.setenv("DATABASE_URL", sqlite_url)
    monkeypatch.setenv("APP_ENV", "testing")
    monkeypatch.setenv("SECRET_KEY", "test-key")
    get_settings.cache_clear()
    try:
        command.upgrade(alembic_cfg, "head")
    finally:
        get_settings.cache_clear()

    engine = create_engine(sqlite_url)
    inspector = inspect(engine)
    tables = set(inspector.get_table_names())
    assert "admin_audit_logs" in tables
    user_cols = {col["name"] for col in inspector.get_columns("users")}
    assert "role" in user_cols
    assert "is_admin" in user_cols
    engine.dispose()
