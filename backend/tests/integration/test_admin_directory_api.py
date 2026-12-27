"""Integration tests for Step 16.3 User & Doctor Directory Management."""

from fastapi.testclient import TestClient

from app.core.security import create_access_token, get_password_hash
from app.database.models import AnalysisSession, Doctor, User
from app.database.repositories import AdminAuditLogRepository, DoctorRepository, UserRepository


def _create_user_and_token(
    db_session,
    *,
    email: str,
    full_name: str,
    role: str = "patient",
    is_admin: bool = False,
    is_active: bool = True,
    is_verified: bool = True,
) -> tuple[User, str]:
    repo = UserRepository(db_session)
    user = repo.create(
        email=email,
        hashed_password=get_password_hash("StrongPass123!"),
        full_name=full_name,
        role=role,
        is_admin=is_admin,
        is_verified=is_verified,
    )
    if not is_active:
        user.is_active = False
        db_session.commit()
        db_session.refresh(user)
    return user, create_access_token(user.id)


def test_directory_endpoints_enforce_rbac(client: TestClient, db_session):
    _, patient_token = _create_user_and_token(
        db_session,
        email="patient.dir@example.com",
        full_name="Patient Dir",
    )
    headers = {"Authorization": f"Bearer {patient_token}"}

    # Unauthenticated -> 401
    assert client.get("/api/v1/admin/users").status_code == 401
    assert client.patch("/api/v1/admin/users/u1", json={"is_active": False}).status_code == 401
    assert client.get("/api/v1/admin/doctors").status_code == 401
    assert client.patch("/api/v1/admin/doctors/d1/verify", json={"is_verified": True}).status_code == 401
    assert client.delete("/api/v1/admin/doctors/synthetic").status_code == 401
    assert client.post("/api/v1/admin/doctors/import", json={"doctors": [{}]}).status_code == 401

    # Non-admin -> 403
    assert client.get("/api/v1/admin/users", headers=headers).status_code == 403
    assert client.patch("/api/v1/admin/users/u1", json={"is_active": False}, headers=headers).status_code == 403
    assert client.get("/api/v1/admin/doctors", headers=headers).status_code == 403
    assert client.patch("/api/v1/admin/doctors/d1/verify", json={"is_verified": True}, headers=headers).status_code == 403
    assert client.delete("/api/v1/admin/doctors/synthetic", headers=headers).status_code == 403
    assert client.post("/api/v1/admin/doctors/import", json={"doctors": [{}]}, headers=headers).status_code == 403


def test_admin_list_and_search_users_with_assessment_counts(client: TestClient, db_session):
    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.users@example.com",
        full_name="Admin Users",
        role="admin",
        is_admin=True,
    )
    u1, _ = _create_user_and_token(
        db_session,
        email="ayesha.khan@example.com",
        full_name="Ayesha Khan",
        is_active=True,
        is_verified=True,
    )
    u2, _ = _create_user_and_token(
        db_session,
        email="bilal.raza@example.com",
        full_name="Bilal Raza",
        is_active=False,
        is_verified=False,
    )

    db_session.add_all(
        [
            AnalysisSession(user_id=u1.id, status="completed", current_phase="completed", progress_percent=100),
            AnalysisSession(user_id=u1.id, status="failed", current_phase="failed", progress_percent=40),
        ]
    )
    db_session.commit()

    headers = {"Authorization": f"Bearer {admin_token}"}
    res = client.get("/api/v1/admin/users", params={"q": "ayesha"}, headers=headers)
    assert res.status_code == 200
    body = res.json()
    assert body["total"] == 1
    item = body["items"][0]
    assert item["id"] == u1.id
    assert item["email"] == "ayesha.khan@example.com"
    assert item["assessment_count"] == 2
    assert "hashed_password" not in item

    res_inactive = client.get("/api/v1/admin/users", params={"is_active": False}, headers=headers)
    assert res_inactive.status_code == 200
    assert res_inactive.json()["total"] == 1
    assert res_inactive.json()["items"][0]["id"] == u2.id


def test_admin_update_user_blocks_self_deactivation_and_invalidates_cache(client: TestClient, db_session):
    admin, admin_token = _create_user_and_token(
        db_session,
        email="admin.self@example.com",
        full_name="Self Admin",
        role="admin",
        is_admin=True,
    )
    target, target_token = _create_user_and_token(
        db_session,
        email="target.user@example.com",
        full_name="Target User",
        is_active=True,
        is_verified=False,
    )
    headers = {"Authorization": f"Bearer {admin_token}"}

    # Warm UserRepository cache for target user
    assert client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {target_token}"}).status_code == 200

    # Self-deactivation must be blocked with 400
    res_self = client.patch(
        f"/api/v1/admin/users/{admin.id}",
        json={"is_active": False},
        headers=headers,
    )
    assert res_self.status_code == 400
    assert "cannot deactivate" in res_self.json()["detail"].lower()

    # Deactivate and verify target user
    res_patch = client.patch(
        f"/api/v1/admin/users/{target.id}",
        json={"is_active": False, "is_verified": True},
        headers=headers,
    )
    assert res_patch.status_code == 200
    patched = res_patch.json()
    assert patched["is_active"] is False
    assert patched["is_verified"] is True

    # Cached identity must be invalidated immediately
    res_me_after = client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {target_token}"})
    assert res_me_after.status_code == 403

    # Unknown user -> 404
    assert client.patch("/api/v1/admin/users/nonexistent-id", json={"is_active": False}, headers=headers).status_code == 404

    logs, total = AdminAuditLogRepository(db_session).list_logs(action="user.update")
    assert total == 2
    outcomes = {log.outcome for log in logs}
    assert outcomes == {"success", "failure"}


def test_admin_doctors_filter_verify_purge_and_import(client: TestClient, db_session):
    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.docs@example.com",
        full_name="Doctors Admin",
        role="admin",
        is_admin=True,
    )
    headers = {"Authorization": f"Bearer {admin_token}"}
    doc_repo = DoctorRepository(db_session)

    real_doc = doc_repo.create(
        id="doc-real-1",
        name="Dr. Sana Tariq",
        specialty="Cardiology",
        hospital_clinic="Aga Khan Hospital",
        city="Karachi",
        area="Stadium Road",
        is_verified=False,
        is_synthetic=True,  # initially flagged synthetic before verification
        is_active=True,
    )
    synth_doc = doc_repo.create(
        id="doc-synth-1",
        name="Dr. Synthetic Demo",
        specialty="Endocrinology",
        hospital_clinic="Demo Clinic",
        city="Lahore",
        area="Gulberg",
        is_verified=False,
        is_synthetic=True,
        is_active=True,
    )

    # Filter doctors by city and synthetic flag
    res_list = client.get(
        "/api/v1/admin/doctors",
        params={"city": "Lahore", "is_synthetic": True},
        headers=headers,
    )
    assert res_list.status_code == 200
    assert res_list.json()["total"] == 1
    assert res_list.json()["items"][0]["id"] == synth_doc.id

    # Verify real_doc -> sets last_verified_at and forces is_synthetic=False
    res_verify = client.patch(
        f"/api/v1/admin/doctors/{real_doc.id}/verify",
        json={
            "specialty": "Interventional Cardiology",
            "hospital_clinic": "Aga Khan University Hospital",
            "latitude": 24.892,
            "longitude": 67.074,
            "is_verified": True,
            "is_active": True,
        },
        headers=headers,
    )
    assert res_verify.status_code == 200
    verified_body = res_verify.json()
    assert verified_body["is_verified"] is True
    assert verified_body["is_synthetic"] is False
    assert verified_body["last_verified_at"] is not None
    assert verified_body["specialty_normalized"] == "interventional_cardiology"

    # Purge synthetic doctors -> deletes synth_doc only, keeps real_doc
    synth_id = synth_doc.id
    real_id = real_doc.id
    res_purge = client.delete("/api/v1/admin/doctors/synthetic", headers=headers)
    assert res_purge.status_code == 200
    assert res_purge.json()["deleted_count"] == 1
    assert res_purge.json()["audit_log_id"]
    db_session.expire_all()
    assert db_session.get(Doctor, synth_id) is None
    assert db_session.get(Doctor, real_id) is not None

    # Batch import with 1 valid new row, 1 update row, and 1 invalid row (missing required fields)
    res_import = client.post(
        "/api/v1/admin/doctors/import",
        json={
            "doctors": [
                {
                    "id": "doc-imported-1",
                    "name": "Dr. Imran Qureshi",
                    "specialty": "Nephrology",
                    "hospital_clinic": "Shifa International",
                    "city": "Islamabad",
                    "area": "H-8",
                    "is_verified": True,
                    "is_synthetic": False,
                },
                {
                    "id": real_doc.id,
                    "name": "Dr. Sana Tariq",
                    "specialty": "Interventional Cardiology",
                    "hospital_clinic": "Aga Khan University Hospital",
                    "city": "Karachi",
                    "area": "Stadium Road",
                    "latitude": 24.892,
                    "longitude": 67.074,
                    "is_verified": True,
                    "is_synthetic": False,
                    "is_active": True,
                },
                {
                    "id": "doc-bad-row",
                    "name": "",
                },
            ]
        },
        headers=headers,
    )
    assert res_import.status_code == 200
    imp = res_import.json()
    assert imp["inserted"] == 1
    assert imp["failed"] == 1
    assert len(imp["errors"]) == 1
    assert imp["errors"][0]["index"] == 2
    assert imp["audit_log_id"]

    logs, total = AdminAuditLogRepository(db_session).list_logs()
    actions = {log.action for log in logs}
    assert {"doctor.verify", "doctor.purge_synthetic", "doctor.import"}.issubset(actions)
