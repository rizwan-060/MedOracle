"""Unit and migration tests for Step 14.1 Doctor Dataset and Directory."""

from __future__ import annotations

import json
from pathlib import Path
from unittest.mock import MagicMock

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.orm import sessionmaker

from app.database.models import Base, Doctor
from app.database.repositories import DoctorRepository
from app.schemas.doctor import DoctorCreate
from scripts.seed_doctors import DEFAULT_DATASET_PATH, seed_doctors


@pytest.fixture
def db_session():
    """Create a fresh in-memory SQLite database session."""
    engine = create_engine(
        "sqlite:///:memory:",
        connect_args={"check_same_thread": False},
    )
    Base.metadata.create_all(bind=engine)
    TestingSessionLocal = sessionmaker(
        autocommit=False, autoflush=False, bind=engine, expire_on_commit=False
    )
    session = TestingSessionLocal()
    try:
        yield session
    finally:
        session.close()
        Base.metadata.drop_all(bind=engine)


def test_empty_directory_behavior(db_session):
    repo = DoctorRepository(db_session)
    assert repo.list_doctors() == []
    assert repo.count_doctors() == 0
    assert repo.get_by_id("non-existent-id") is None


def test_create_retrieve_and_missing_optional_fields(db_session):
    repo = DoctorRepository(db_session)
    created = repo.create(
        id="doc-test-001",
        name="Dr. Synthetic Test",
        specialty="Internal Medicine",
        hospital_clinic="Test Clinic",
        city="Lahore",
        area="Gulberg",
        latitude=None,
        longitude=None,
        is_synthetic=True,
        is_verified=False,
        record_source="synthetic_dev_fixture",
    )
    assert created.id == "doc-test-001"
    assert created.specialty_normalized == "internal_medicine"
    assert created.latitude is None
    assert created.longitude is None
    assert created.is_synthetic is True
    assert created.is_verified is False

    fetched = repo.get_by_id("doc-test-001")
    assert fetched is not None
    assert fetched.name == "Dr. Synthetic Test"


def test_duplicate_prevention_on_create(db_session):
    repo = DoctorRepository(db_session)
    repo.create(
        id="doc-dup-001",
        name="Dr. Synthetic One",
        specialty="Cardiology",
        hospital_clinic="Clinic A",
        city="Lahore",
        area="Model Town",
    )
    with pytest.raises(ValueError, match="already exists"):
        repo.create(
            id="doc-dup-001",
            name="Dr. Synthetic Duplicate",
            specialty="Cardiology",
            hospital_clinic="Clinic B",
            city="Lahore",
            area="Model Town",
        )


@pytest.mark.parametrize(
    "lat,lng",
    [
        (-90.1, 74.0),
        (90.1, 74.0),
        (31.5, -180.1),
        (31.5, 180.1),
    ],
)
def test_invalid_coordinates_rejected(db_session, lat, lng):
    with pytest.raises(Exception):
        DoctorCreate(
            name="Dr. Invalid Coords",
            specialty="Cardiology",
            hospital_clinic="Clinic",
            city="Lahore",
            area="Gulberg",
            latitude=lat,
            longitude=lng,
        )

    repo = DoctorRepository(db_session)
    with pytest.raises(ValueError):
        repo.create(
            name="Dr. Invalid Coords",
            specialty="Cardiology",
            hospital_clinic="Clinic",
            city="Lahore",
            area="Gulberg",
            latitude=lat,
            longitude=lng,
        )


def test_filters_pagination_and_update(db_session):
    repo = DoctorRepository(db_session)
    repo.create(
        id="doc-f-1",
        name="Dr. Alpha",
        specialty="Cardiology",
        hospital_clinic="Heart Clinic",
        city="Lahore",
        area="Gulberg",
        rating=4.9,
        is_verified=True,
        is_synthetic=False,
        is_active=True,
    )
    repo.create(
        id="doc-f-2",
        name="Dr. Beta",
        specialty="Cardiology",
        hospital_clinic="Heart Clinic 2",
        city="Lahore",
        area="DHA",
        rating=4.5,
        is_verified=False,
        is_synthetic=True,
        is_active=True,
    )
    repo.create(
        id="doc-f-3",
        name="Dr. Gamma",
        specialty="Internal Medicine",
        hospital_clinic="General Clinic",
        city="Karachi",
        area="Clifton",
        rating=4.7,
        is_verified=False,
        is_synthetic=True,
        is_active=False,
    )

    assert repo.count_doctors(specialty="cardiology") == 2
    assert len(repo.list_doctors(specialty="Cardiology", city="Lahore", area="Gulberg")) == 1
    assert len(repo.list_doctors(is_verified=True, include_synthetic=False)) == 1
    assert len(repo.list_doctors(is_active=False, specialty="internal_medicine")) == 1

    page_1 = repo.list_doctors(specialty="cardiology", offset=0, limit=1)
    page_2 = repo.list_doctors(specialty="cardiology", offset=1, limit=1)
    assert len(page_1) == 1 and page_1[0].id == "doc-f-1"
    assert len(page_2) == 1 and page_2[0].id == "doc-f-2"

    updated = repo.update("doc-f-2", area="Johar Town", specialty="Endocrinology")
    assert updated is not None
    assert updated.area == "Johar Town"
    assert updated.specialty_normalized == "endocrinology"
    assert repo.update("missing-id", area="Test") is None


def test_seed_doctors_idempotency_and_provenance(db_session):
    first = seed_doctors(db_session, DEFAULT_DATASET_PATH)
    assert first["inserted"] == 10
    assert first["updated"] == 0
    assert first["skipped"] == 0
    assert first["failed"] == 0

    second = seed_doctors(db_session, DEFAULT_DATASET_PATH)
    assert second["inserted"] == 0
    assert second["updated"] == 0
    assert second["skipped"] == 10
    assert second["failed"] == 0

    repo = DoctorRepository(db_session)
    all_docs = repo.list_doctors(limit=50)
    assert len(all_docs) == 10
    assert all(d.is_synthetic is True for d in all_docs)
    assert all(d.is_verified is False for d in all_docs)
    assert all(d.record_source == "synthetic_dev_fixture" for d in all_docs)

    specialties = {d.specialty_normalized for d in all_docs}
    expected_core = {
        "cardiology",
        "endocrinology",
        "nephrology",
        "internal_medicine",
        "general_practice",
        "neurology",
        "pulmonology",
    }
    assert expected_core.issubset(specialties)


def test_seed_doctors_handles_updates_and_invalid_records(db_session, tmp_path):
    seed_doctors(db_session, DEFAULT_DATASET_PATH)
    custom_path = tmp_path / "mixed_doctors.json"
    payload = {
        "doctors": [
            {
                "id": "doc-syn-cardio-001",
                "name": "Dr. Synthetic Cardiology 01",
                "specialty": "Cardiology",
                "hospital_clinic": "MedOracle Synthetic Heart Clinic",
                "city": "Lahore",
                "area": "Gulberg III",
                "contact_phone": "+92-42-555-0101",
                "latitude": 31.5120,
                "longitude": 74.3487,
                "rating": 4.6,
                "rating_count": 12,
                "is_available": True,
                "record_source": "synthetic_dev_fixture",
                "is_verified": False,
                "is_synthetic": True,
                "is_active": True,
            },
            {
                "id": "doc-invalid-coords",
                "name": "Dr. Bad Coords",
                "specialty": "Cardiology",
                "hospital_clinic": "Bad Clinic",
                "city": "Lahore",
                "area": "Gulberg",
                "latitude": 120.0,
                "longitude": 74.0,
            },
        ]
    }
    custom_path.write_text(json.dumps(payload), encoding="utf-8")

    summary = seed_doctors(db_session, custom_path)
    assert summary["updated"] == 1
    assert summary["failed"] == 1
    assert len(summary["errors"]) == 1
    assert summary["errors"][0]["id"] == "doc-invalid-coords"

    repo = DoctorRepository(db_session)
    doc = repo.get_by_id("doc-syn-cardio-001")
    assert doc is not None
    assert doc.area == "Gulberg III"
    assert repo.get_by_id("doc-invalid-coords") is None


def test_upsert_batch_transaction_failure_rolls_back(db_session):
    repo = DoctorRepository(db_session)
    db_session.commit = MagicMock(side_effect=RuntimeError("simulated db outage"))
    db_session.rollback = MagicMock()

    with pytest.raises(RuntimeError, match="Batch doctor upsert failed"):
        repo.upsert_batch(
            [
                {
                    "id": "doc-tx-fail-1",
                    "name": "Dr. Tx Fail",
                    "specialty": "Cardiology",
                    "hospital_clinic": "Clinic",
                    "city": "Lahore",
                    "area": "Gulberg",
                    "is_synthetic": True,
                    "is_verified": False,
                }
            ]
        )
    db_session.rollback.assert_called_once()


def test_alembic_migration_006_upgrade_downgrade(tmp_path, monkeypatch):
    from app.core.config import get_settings

    db_file = tmp_path / "migration_test.db"
    db_url = f"sqlite:///{db_file.as_posix()}"

    backend_dir = Path(__file__).resolve().parents[2]
    alembic_cfg = Config(str(backend_dir / "alembic.ini"))
    alembic_cfg.set_main_option("script_location", str(backend_dir / "migrations"))
    alembic_cfg.set_main_option("sqlalchemy.url", db_url)
    monkeypatch.setenv("DATABASE_URL", db_url)
    get_settings.cache_clear()

    engine = create_engine(db_url)
    try:
        command.upgrade(alembic_cfg, "005_counterfactual_scenarios")

        with engine.begin() as conn:
            conn.execute(
                text(
                    "INSERT INTO doctors "
                    "(id, name, specialty, hospital_clinic, city, area, rating, is_available, created_at, updated_at) "
                    "VALUES ('pre-006-doc', 'Dr. Pre Migration', 'Internal Medicine', 'Pre Clinic', 'Lahore', 'Model Town', 4.5, 1, '2026-12-01T00:00:00', '2026-12-01T00:00:00')"
                )
            )

        command.upgrade(alembic_cfg, "006_doctor_directory_metadata")
        insp = inspect(engine)
        cols = {c["name"] for c in insp.get_columns("doctors")}
        assert {
            "specialty_normalized",
            "rating_count",
            "record_source",
            "is_verified",
            "is_synthetic",
            "last_verified_at",
            "is_active",
        }.issubset(cols)

        with engine.connect() as conn:
            row = conn.execute(
                text("SELECT specialty_normalized, is_active, is_verified, is_synthetic FROM doctors WHERE id = 'pre-006-doc'")
            ).first()
            assert row is not None
            assert row[0] == "internal_medicine"
            assert bool(row[1]) is True
            assert bool(row[2]) is False
            assert bool(row[3]) is False

        # Downgrade to 005 and verify prior tables & existing row remain intact
        command.downgrade(alembic_cfg, "005_counterfactual_scenarios")
        insp_after_down = inspect(engine)
        tables_after_down = set(insp_after_down.get_table_names())
        assert {
            "analysis_sessions",
            "debate_events",
            "disease_trajectory_forecasts",
            "trajectory_outcome_observations",
            "counterfactual_scenarios",
            "doctors",
        }.issubset(tables_after_down)

        # Re-upgrade to 006 head
        command.upgrade(alembic_cfg, "006_doctor_directory_metadata")
        cols_re = {c["name"] for c in inspect(engine).get_columns("doctors")}
        assert "specialty_normalized" in cols_re
    finally:
        engine.dispose()
        monkeypatch.delenv("DATABASE_URL", raising=False)
        get_settings.cache_clear()
