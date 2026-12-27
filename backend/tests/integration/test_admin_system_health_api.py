"""Integration and unit tests for Step 16.2 System Health, DB Integrity & Cache Remediation."""

from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient

from app.core.cache import CacheManager
from app.core.security import create_access_token, get_password_hash
from app.database.models import AdminAuditLog, AnalysisSession, User
from app.database.repositories import AdminAuditLogRepository, UserRepository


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


def test_system_health_and_remediation_enforce_rbac(client: TestClient, db_session):
    _, patient_token = _create_user_and_token(
        db_session,
        email="patient.sys@example.com",
        full_name="Patient",
    )
    patient_headers = {"Authorization": f"Bearer {patient_token}"}

    # Unauthenticated -> 401
    assert client.get("/api/v1/admin/health/db").status_code == 401
    assert client.post("/api/v1/admin/db/repair-sessions", json={"timeout_minutes": 15, "dry_run": True}).status_code == 401
    assert client.post("/api/v1/admin/cache/flush", json={}).status_code == 401

    # Non-admin -> 403
    assert client.get("/api/v1/admin/health/db", headers=patient_headers).status_code == 403
    assert client.post("/api/v1/admin/db/repair-sessions", json={"timeout_minutes": 15, "dry_run": True}, headers=patient_headers).status_code == 403
    assert client.post("/api/v1/admin/cache/flush", json={}, headers=patient_headers).status_code == 403


def test_admin_db_health_reports_alembic_integrity_and_cache(client: TestClient, db_session):
    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.health@example.com",
        full_name="Health Admin",
        role="admin",
        is_admin=True,
    )
    patient, _ = _create_user_and_token(
        db_session,
        email="patient.health@example.com",
        full_name="Patient Health",
    )

    now = datetime.now(timezone.utc)
    stuck_session = AnalysisSession(
        user_id=patient.id,
        status="running",
        current_phase="consensus_debate",
        progress_percent=55,
        reasoning_graph_source_hash="stale-hash-001",
        updated_at=now - timedelta(minutes=45),
    )
    completed_no_verdict = AnalysisSession(
        user_id=patient.id,
        status="completed",
        current_phase="completed",
        progress_percent=100,
        consensus_verdict=None,
        updated_at=now,
    )
    db_session.add_all([stuck_session, completed_no_verdict])
    db_session.commit()

    res = client.get(
        "/api/v1/admin/health/db",
        params={"timeout_minutes": 15},
        headers={"Authorization": f"Bearer {admin_token}"},
    )
    assert res.status_code == 200
    body = res.json()
    assert body["db_connected"] is True
    assert body["alembic_head_revision"] == "008_admin_rbac_and_audit_logs"
    assert body["timeout_minutes"] == 15
    assert body["stuck_sessions_count"] == 1
    summary = body["integrity_summary"]
    assert summary["completed_sessions_missing_verdict"] == 1
    assert summary["sessions_with_stale_graph_hash"] == 1
    assert summary["total_anomalies"] >= 2
    assert "backend" in body["cache_stats"]
    assert "status" in body["redis_store_health"]


def test_repair_sessions_dry_run_and_execute_with_audit_log(client: TestClient, db_session):
    CacheManager.reset_instance()
    cache = CacheManager.get_instance()

    admin, admin_token = _create_user_and_token(
        db_session,
        email="admin.repair@example.com",
        full_name="Repair Admin",
        role="admin",
        is_admin=True,
    )
    patient, _ = _create_user_and_token(
        db_session,
        email="patient.repair@example.com",
        full_name="Patient Repair",
    )
    headers = {"Authorization": f"Bearer {admin_token}"}

    now = datetime.now(timezone.utc)
    stuck = AnalysisSession(
        user_id=patient.id,
        status="running",
        current_phase="agent_analysis",
        progress_percent=25,
        reasoning_graph_source_hash="hash-stuck-1",
        updated_at=now - timedelta(minutes=40),
    )
    fresh = AnalysisSession(
        user_id=patient.id,
        status="running",
        current_phase="agent_analysis",
        progress_percent=30,
        updated_at=now - timedelta(minutes=2),
    )
    db_session.add_all([stuck, fresh])
    db_session.commit()

    session_cache_key = cache.build_key("session", stuck.id)
    cache.set(session_cache_key, {"status": "running", "user_id": patient.id})

    # 1. Dry-run preview must NOT mutate DB or cache
    res_dry = client.post(
        "/api/v1/admin/db/repair-sessions",
        json={"timeout_minutes": 15, "dry_run": True, "invalidate_stale_hashes": True},
        headers=headers,
    )
    assert res_dry.status_code == 200
    dry_data = res_dry.json()
    assert dry_data["dry_run"] is True
    assert dry_data["repaired_count"] == 1
    assert dry_data["repaired_session_ids"] == [stuck.id]
    assert dry_data["stale_hashes_invalidated"] == 1
    assert dry_data["audit_log_id"]

    db_session.expire_all()
    assert db_session.get(AnalysisSession, stuck.id).status == "running"
    assert cache.get(session_cache_key) is not None

    # 2. Execute repair -> marks stuck as failed, clears hash & cache, leaves fresh running
    res_exec = client.post(
        "/api/v1/admin/db/repair-sessions",
        json={"timeout_minutes": 15, "dry_run": False, "invalidate_stale_hashes": True},
        headers=headers,
    )
    assert res_exec.status_code == 200
    exec_data = res_exec.json()
    assert exec_data["dry_run"] is False
    assert exec_data["repaired_count"] == 1
    assert exec_data["repaired_session_ids"] == [stuck.id]
    assert exec_data["stale_hashes_invalidated"] == 1

    db_session.expire_all()
    stuck_refreshed = db_session.get(AnalysisSession, stuck.id)
    fresh_refreshed = db_session.get(AnalysisSession, fresh.id)
    assert stuck_refreshed.status == "failed"
    assert stuck_refreshed.current_phase == "failed"
    assert "timed out after 15 minute" in (stuck_refreshed.error_message or "")
    assert stuck_refreshed.reasoning_graph_source_hash is None
    assert fresh_refreshed.status == "running"
    assert cache.get(session_cache_key) is None

    logs, total = AdminAuditLogRepository(db_session).list_logs(action="db.repair_sessions")
    assert total == 2
    assert logs[0].admin_user_id == admin.id


def test_cache_flush_scoped_and_full_with_audit_log(client: TestClient, db_session):
    CacheManager.reset_instance()
    cache = CacheManager.get_instance()

    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.cache@example.com",
        full_name="Cache Admin",
        role="admin",
        is_admin=True,
    )
    headers = {"Authorization": f"Bearer {admin_token}"}

    k_db_1 = cache.build_key("db", "user", "u1")
    k_db_2 = cache.build_key("db", "patient_profile", "u1")
    k_llm = cache.build_key("llm", "text", "hash1")
    cache.set(k_db_1, {"id": "u1"})
    cache.set(k_db_2, {"id": "p1"})
    cache.set(k_llm, {"text": "kept"})

    # Scoped prefix flush
    res_scoped = client.post(
        "/api/v1/admin/cache/flush",
        json={"prefix": "db:"},
        headers=headers,
    )
    assert res_scoped.status_code == 200
    scoped_body = res_scoped.json()
    assert scoped_body["status"] == "flushed"
    assert scoped_body["pattern"] == f"{cache.prefix}:db:*"
    # Includes k_db_1, k_db_2, plus the cached admin user key populated by require_admin
    assert scoped_body["keys_deleted"] >= 2
    assert scoped_body["audit_log_id"]
    assert cache.get(k_db_1) is None
    assert cache.get(k_db_2) is None
    assert cache.get(k_llm) is not None

    # Full prefix flush
    res_full = client.post(
        "/api/v1/admin/cache/flush",
        json={},
        headers=headers,
    )
    assert res_full.status_code == 200
    full_body = res_full.json()
    assert full_body["pattern"] == f"{cache.prefix}:*"
    assert full_body["keys_deleted"] >= 1
    assert cache.get(k_llm) is None

    # Invalid prefix with whitespace rejected cleanly
    res_invalid = client.post(
        "/api/v1/admin/cache/flush",
        json={"prefix": "bad prefix"},
        headers=headers,
    )
    assert res_invalid.status_code == 422

    logs, total = AdminAuditLogRepository(db_session).list_logs(action="cache.flush")
    assert total == 2
