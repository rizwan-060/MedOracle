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
    assert sess.reasoning_graph_version == "1.0.0"
    assert sess.reasoning_graph_source_hash == data["source_hash"]


def test_explainability_stale_graph_invalidation_and_private_reasoning_rejection(client, db_session):
    """Verify stale schema/source_hash triggers recompute and private reasoning keys are rejected on POST."""
    from app.database.models import DebateEventRecord

    owner, sess, owner_token = _seed_user_and_session(db_session, "stale_rg@example.com", "sess-stale-1")
    db_session.add(
        DebateEventRecord(
            id="ev-rg-1",
            session_id=sess.id,
            sequence_number=1,
            event_type="debate_started",
            status="info",
            payload={"mode": "full"},
            evidence_references=[],
            event_metadata={},
        )
    )
    # Seed stale older-version graph
    sess.reasoning_graph = {"nodes": [{"id": "old", "label": "Old", "type": "consensus"}], "edges": []}
    sess.reasoning_graph_version = "0.9.0"
    sess.reasoning_graph_source_hash = "stale_hash"
    db_session.commit()

    res = client.get(
        f"/api/v1/analysis/{sess.id}/reasoning-graph",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert res.status_code == 200
    body = res.json()
    assert body["schema_version"] == "1.0.0"
    assert body["root_node_id"] == "consensus:verdict"
    assert len(body["debate_event_refs"]) == 1
    assert body["debate_event_refs"][0]["event_id"] == "ev-rg-1"

    # Private reasoning rejected on POST
    bad_res = client.post(
        "/api/v1/analysis/explainability/export",
        json={
            "session_id": "sess-bad-1",
            "agent_outputs": [{"agent_role": "Symptom", "findings": "x", "chain_of_thought": "secret"}],
        },
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert bad_res.status_code == 422


def test_alembic_migration_003_reasoning_graph_metadata_upgrade_and_downgrade(tmp_path, monkeypatch):
    """Verify Alembic migration 003_reasoning_graph_metadata upgrades and downgrades cleanly."""
    from pathlib import Path
    from alembic import command
    from alembic.config import Config
    from sqlalchemy import create_engine, inspect
    from app.core.config import get_settings

    db_file = tmp_path / "alembic_003.sqlite"
    db_url = f"sqlite:///{db_file}"
    monkeypatch.setenv("DATABASE_URL", db_url)
    get_settings.cache_clear()

    backend_dir = Path(__file__).resolve().parents[2]
    cfg = Config(str(backend_dir / "alembic.ini"))
    cfg.set_main_option("script_location", str(backend_dir / "migrations"))
    cfg.set_main_option("sqlalchemy.url", db_url)

    try:
        command.upgrade(cfg, "head")
        eng = create_engine(db_url)
        cols = {c["name"] for c in inspect(eng).get_columns("analysis_sessions")}
        assert {"reasoning_graph_version", "reasoning_graph_source_hash", "reasoning_graph_updated_at"}.issubset(cols)
        eng.dispose()

        command.downgrade(cfg, "002_debate_events")
        eng2 = create_engine(db_url)
        cols2 = {c["name"] for c in inspect(eng2).get_columns("analysis_sessions")}
        assert "reasoning_graph_version" not in cols2
        assert "reasoning_graph_source_hash" not in cols2
        eng2.dispose()
    finally:
        get_settings.cache_clear()


def test_concurrent_get_and_stale_overwrite_prevention_and_invalid_cache_recovery(client, db_session, monkeypatch):
    """Verify CAS update prevents stale overwrites, invalid cached graphs regenerate, and DB errors stay safe."""
    from concurrent.futures import ThreadPoolExecutor
    from sqlalchemy import create_engine, update as sa_update
    from sqlalchemy.orm import sessionmaker
    from app.database.session import Base
    from app.api.v1 import analysis as analysis_api

    owner, sess, owner_token = _seed_user_and_session(db_session, "cas_rg@example.com", "sess-cas-1")

    # 1. Invalid cached graph payload is safely regenerated without 500
    sess.reasoning_graph = {"invalid": "corrupted_payload"}
    sess.reasoning_graph_version = "1.0.0"
    db_session.commit()

    res = client.get(
        f"/api/v1/analysis/{sess.id}/reasoning-graph",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert res.status_code == 200
    assert res.json()["root_node_id"] == "consensus:verdict"

    # 2. Simulate stale CAS: if DB hash changed mid-flight, conditional UPDATE writes 0 rows and keeps newer hash
    db_session.refresh(sess)
    newer_hash = "newer_authoritative_hash_value_12345"
    db_session.execute(
        sa_update(AnalysisSession)
        .where(AnalysisSession.id == sess.id)
        .values(reasoning_graph_source_hash=newer_hash)
    )
    db_session.commit()

    # Force a DB error during persistence in one call and verify GET still returns valid graph without 500
    orig_execute = db_session.execute

    def _fail_update(stmt, *args, **kwargs):
        if getattr(stmt, "is_update", False):
            raise RuntimeError("simulated db interruption")
        return orig_execute(stmt, *args, **kwargs)

    monkeypatch.setattr(db_session, "execute", _fail_update)
    res_db_err = client.get(
        f"/api/v1/analysis/{sess.id}/reasoning-graph",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert res_db_err.status_code == 200
    assert res_db_err.json()["root_node_id"] == "consensus:verdict"
    monkeypatch.undo()

    # 3. Concurrent identical source-hash reads/writes converge cleanly without errors
    res_list = []

    def _call():
        return analysis_api.export_reasoning_graph(
            analysis_api.ExplainabilityExportRequest(
                session_id="sess-conc-exp",
                agent_outputs=[{"agent_role": "Symptom Specialist", "findings": "Chest pain", "confidence": 80.0}],
            ),
            current_user=owner,
        )

    with ThreadPoolExecutor(max_workers=4) as pool:
        res_list = list(pool.map(lambda _: _call(), range(4)))
    hashes = {r.reasoning_graph.source_hash for r in res_list}
    assert len(hashes) == 1


def test_clinical_source_data_race_prevents_stale_persistence(client, db_session, monkeypatch):
    """If clinical source data changes mid-flight, stale graph must NOT be persisted to DB."""
    from sqlalchemy import update as sa_update
    from app.agents.explainability_agent import ExplainabilityAgent

    owner, sess, owner_token = _seed_user_and_session(db_session, "race_rg@example.com", "sess-race-1")
    orig_export = ExplainabilityAgent.export_reasoning_graph
    mutated = {"done": False}

    def _racy_export(self, *args, **kwargs):
        graph = orig_export(self, *args, **kwargs)
        if not mutated["done"]:
            mutated["done"] = True
            # Simulate concurrent clinical source update while graph generation was in-flight
            db_session.execute(
                sa_update(AnalysisSession)
                .where(AnalysisSession.id == sess.id)
                .values(
                    consensus_verdict={
                        "overall_outcome": "consensus_reached",
                        "resolution_summary": "Updated high-urgency verdict V2.",
                    }
                )
            )
            db_session.commit()
        return graph

    monkeypatch.setattr(ExplainabilityAgent, "export_reasoning_graph", _racy_export)
    res1 = client.get(
        f"/api/v1/analysis/{sess.id}/reasoning-graph",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert res1.status_code == 200
    db_session.refresh(sess)
    # Stale V1 graph was NOT persisted because clinical source data changed mid-flight
    assert sess.reasoning_graph_source_hash is None

    # Subsequent GET generates and persists the authoritative V2 graph
    monkeypatch.undo()
    res2 = client.get(
        f"/api/v1/analysis/{sess.id}/reasoning-graph",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert res2.status_code == 200
    db_session.refresh(sess)
    assert sess.reasoning_graph_source_hash == res2.json()["source_hash"]
    assert "Updated high-urgency verdict V2." in res2.json()["narrative_summary"]


def test_cas_update_rejects_source_change_between_requery_and_update(client, db_session, monkeypatch):
    """If updated_at changes between re-query and CAS UPDATE, UPDATE matches 0 rows and skips persistence."""
    from datetime import datetime, timedelta, timezone
    from sqlalchemy import update as sa_update
    from sqlalchemy.orm import Session as OrmSession
    from sqlalchemy.sql.dml import Update

    owner, sess, owner_token = _seed_user_and_session(db_session, "cas_gap@example.com", "sess-cas-gap-1")
    orig_execute = OrmSession.execute
    injected = {"done": False}

    def _race_between_requery_and_update(self, stmt, *args, **kwargs):
        if isinstance(stmt, Update) and not injected["done"]:
            injected["done"] = True
            # Simulate another writer bumping updated_at right before our CAS UPDATE executes
            orig_execute(
                self,
                sa_update(AnalysisSession)
                .where(AnalysisSession.id == sess.id)
                .values(updated_at=datetime.now(timezone.utc) + timedelta(seconds=30)),
            )
        return orig_execute(self, stmt, *args, **kwargs)

    monkeypatch.setattr(OrmSession, "execute", _race_between_requery_and_update)
    res = client.get(
        f"/api/v1/analysis/{sess.id}/reasoning-graph",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert res.status_code == 200
    monkeypatch.undo()

    db_session.refresh(sess)
    assert sess.reasoning_graph_source_hash is None
