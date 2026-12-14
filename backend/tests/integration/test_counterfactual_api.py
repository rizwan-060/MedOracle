"""Integration tests for Step 13.3 Counterfactual Lifestyle Simulator API & Migration."""

from app.core.security import create_access_token, get_password_hash
from app.database.models import User


def _create_user_headers(db_session, email: str):
    user = User(
        email=email,
        hashed_password=get_password_hash("StrongPass123!"),
        full_name="CF Test User",
        is_active=True,
    )
    db_session.add(user)
    db_session.commit()
    db_session.refresh(user)
    token = create_access_token(subject=user.id)
    return user, {"Authorization": f"Bearer {token}"}


def test_counterfactual_api_requires_authentication(client):
    """Unauthenticated counterfactual requests must return 401."""
    res = client.post(
        "/api/v1/counterfactual/simulate",
        json={"interventions": [{"intervention_type": "physical_activity", "parameters": {"target_minutes_per_week": 150}}]},
    )
    assert res.status_code == 401
    assert client.get("/api/v1/counterfactual/scenarios").status_code == 401


def test_counterfactual_lifecycle_baseline_reuse_and_tenant_isolation(client, db_session):
    """Verify simulate (with baseline reuse), list, get, delete, and strict 403 cross-tenant isolation."""
    _, headers_a = _create_user_headers(db_session, "cf_owner@example.com")
    _, headers_b = _create_user_headers(db_session, "cf_other@example.com")

    # 1. Create Step 13.2 baseline forecast for User A
    fc_res = client.post(
        "/api/v1/trajectory/forecast",
        headers=headers_a,
        json={"disease_domain": "cardiovascular", "current_risk_percent": 25.0},
    )
    assert fc_res.status_code == 200
    fc_id = fc_res.json()["forecast"]["forecast_id"]

    # 2. User B cannot simulate against User A's baseline forecast
    bad_sim = client.post(
        "/api/v1/counterfactual/simulate",
        headers=headers_b,
        json={
            "baseline_forecast_id": fc_id,
            "interventions": [{"intervention_type": "physical_activity", "parameters": {"target_minutes_per_week": 150}}],
        },
    )
    assert bad_sim.status_code == 403

    # 3. User A simulates against their own baseline forecast
    sim_res = client.post(
        "/api/v1/counterfactual/simulate",
        headers=headers_a,
        json={
            "baseline_forecast_id": fc_id,
            "interventions": [
                {"intervention_type": "physical_activity", "parameters": {"target_minutes_per_week": 150}},
                {"intervention_type": "dietary_modification", "parameters": {"diet_pattern": "mediterranean"}},
            ],
        },
    )
    assert sim_res.status_code == 200
    body = sim_res.json()
    assert body["persisted"] is True
    sc_id = body["scenario"]["scenario_id"]
    assert body["scenario"]["baseline_forecast_id"] == fc_id
    assert body["scenario"]["status"] == "completed"

    # 4. List & Get for User A, 403 for User B
    list_a = client.get("/api/v1/counterfactual/scenarios", headers=headers_a)
    assert list_a.status_code == 200
    assert any(s["scenario_id"] == sc_id for s in list_a.json())

    assert client.get(f"/api/v1/counterfactual/scenarios/{sc_id}", headers=headers_a).status_code == 200
    assert client.get(f"/api/v1/counterfactual/scenarios/{sc_id}", headers=headers_b).status_code == 403
    assert client.delete(f"/api/v1/counterfactual/scenarios/{sc_id}", headers=headers_b).status_code == 403

    # 5. User A deletes their scenario
    assert client.delete(f"/api/v1/counterfactual/scenarios/{sc_id}", headers=headers_a).status_code == 204
    assert client.get(f"/api/v1/counterfactual/scenarios/{sc_id}", headers=headers_a).status_code == 404


def test_alembic_migration_005_counterfactual_scenarios_upgrade_and_downgrade(tmp_path, monkeypatch):
    """Verify Alembic migration 005_counterfactual_scenarios upgrades and downgrades cleanly."""
    from pathlib import Path
    from alembic import command
    from alembic.config import Config
    from sqlalchemy import create_engine, inspect
    from app.core.config import get_settings

    db_file = tmp_path / "alembic_005.sqlite"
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
        assert "counterfactual_scenarios" in inspect(eng).get_table_names()
        eng.dispose()

        command.downgrade(cfg, "004_disease_trajectory")
        eng2 = create_engine(db_url)
        assert "counterfactual_scenarios" not in inspect(eng2).get_table_names()
        eng2.dispose()
    finally:
        get_settings.cache_clear()

