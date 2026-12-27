"""Integration tests for Step 16.6 Parallel & Distributed Worker Telemetry."""

from fastapi.testclient import TestClient

from app.core.security import create_access_token, get_password_hash
from app.database.models import AgentOutput, AnalysisSession, DebateEventRecord, User
from app.database.repositories import UserRepository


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


def test_worker_telemetry_endpoints_enforce_rbac(client: TestClient, db_session):
    _, patient_token = _create_user_and_token(
        db_session,
        email="patient.workers@example.com",
        full_name="Patient Workers",
    )
    headers = {"Authorization": f"Bearer {patient_token}"}

    assert client.get("/api/v1/admin/workers").status_code == 401
    assert client.get("/api/v1/admin/workers/jobs/job-1").status_code == 401
    assert client.get("/api/v1/admin/workers", headers=headers).status_code == 403
    assert client.get("/api/v1/admin/workers/jobs/job-1", headers=headers).status_code == 403


def test_admin_workers_returns_celery_and_langgraph_state(client: TestClient, db_session, monkeypatch):
    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.workers@example.com",
        full_name="Workers Admin",
        role="admin",
        is_admin=True,
    )
    patient, _ = _create_user_and_token(
        db_session,
        email="patient.w.secret@example.com",
        full_name="Secret Worker Patient",
    )
    headers = {"Authorization": f"Bearer {admin_token}"}

    s_running = AnalysisSession(
        user_id=patient.id,
        status="running",
        current_phase="running:claim-tok-1",
        progress_percent=45,
    )
    s_pending = AnalysisSession(
        user_id=patient.id,
        status="pending",
        current_phase="queued",
        progress_percent=0,
    )
    db_session.add_all([s_running, s_pending])
    db_session.commit()

    monkeypatch.setattr(
        "app.services.admin.worker_telemetry_service.celery_health_check",
        lambda: {
            "status": "healthy",
            "healthy": True,
            "broker_configured": True,
            "broker_connected": True,
            "workers_available": True,
            "worker_count": 1,
            "workers": ["celery@medoracle-node-1"],
            "registered_task_available": True,
            "active_tasks": 1,
            "reserved_tasks": 2,
            "task_always_eager": False,
        },
    )

    res = client.get("/api/v1/admin/workers", headers=headers)
    assert res.status_code == 200
    body = res.json()
    assert body["active_jobs_count"] == 1
    assert body["pending_jobs_count"] == 1
    assert body["mpi4py_configured"] is False
    assert "mpi4py" in body["supported_runtimes"]

    workers_by_type = {w["runtime_type"]: w for w in body["workers"]}
    assert workers_by_type["celery"]["worker_id"] == "celery@medoracle-node-1"
    assert workers_by_type["celery"]["status"] == "online"
    assert workers_by_type["celery"]["active_tasks"] == 1
    assert workers_by_type["langgraph"]["status"] == "busy"
    assert workers_by_type["langgraph"]["active_tasks"] == 1
    assert workers_by_type["langgraph"]["reserved_tasks"] == 1
    assert patient.email not in res.text
    assert patient.full_name not in res.text


def test_admin_worker_job_dag_returns_react_flow_nodes_and_edges(client: TestClient, db_session):
    _, admin_token = _create_user_and_token(
        db_session,
        email="admin.dag@example.com",
        full_name="DAG Admin",
        role="admin",
        is_admin=True,
    )
    patient, _ = _create_user_and_token(
        db_session,
        email="patient.dag.secret@example.com",
        full_name="Secret DAG Patient",
    )
    headers = {"Authorization": f"Bearer {admin_token}"}

    sess = AnalysisSession(
        user_id=patient.id,
        status="running",
        current_phase="debate_node",
        progress_percent=65,
        disease_trajectory=None,
    )
    db_session.add(sess)
    db_session.flush()

    db_session.add(
        AgentOutput(
            analysis_session_id=sess.id,
            agent_role="symptom_agent",
            round_number=1,
            findings="Exertional dyspnea",
            confidence=84.5,
            confidence_delta=0.0,
        )
    )
    db_session.add(
        DebateEventRecord(
            id="dag-evt-1",
            session_id=sess.id,
            schema_version="1.0.0",
            sequence_number=1,
            event_type="debate_started",
            agent_role="consensus_agent",
            round_number=1,
            status="info",
            evidence_references=[],
            payload={},
            event_metadata={},
        )
    )
    db_session.commit()

    res = client.get(f"/api/v1/admin/workers/jobs/{sess.id}", headers=headers)
    assert res.status_code == 200
    dag = res.json()
    assert dag["job_id"] == sess.id
    assert dag["patient_ref"].startswith("pt_")
    assert len(dag["nodes"]) == 11
    assert len(dag["edges"]) == 10

    nodes_by_id = {n["id"]: n for n in dag["nodes"]}
    assert nodes_by_id["symptom_node"]["data"]["status"] == "completed"
    assert nodes_by_id["symptom_node"]["data"]["confidence"] == 84.5
    assert nodes_by_id["debate_node"]["data"]["status"] == "running"
    assert nodes_by_id["explainability_node"]["data"]["status"] == "pending"
    assert patient.id not in res.text
    assert patient.email not in res.text
    assert patient.full_name not in res.text

    # Unknown job -> 404
    assert client.get("/api/v1/admin/workers/jobs/nonexistent-job", headers=headers).status_code == 404
