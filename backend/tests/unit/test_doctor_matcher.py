"""Unit tests for Step 14.2 Specialty Mapper, Haversine Proximity, Eligibility, and Ranking."""

from __future__ import annotations

import pytest
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.database.models import Base
from app.database.repositories import DoctorRepository
from app.doctors.proximity import (
    compute_doctor_distance_km,
    haversine_km,
    validate_coordinates,
)
from app.doctors.recommendations import (
    EMERGENCY_CARE_WARNING,
    MANDATORY_DISCLAIMER,
    bayesian_weighted_rating,
    recommend_doctors_for_consensus,
)
from app.doctors.specialty_mapper import map_consensus_to_specialties


@pytest.fixture
def db_session():
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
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


@pytest.mark.parametrize(
    "category,expected_specialty",
    [
        ("coronary_artery_disease", "cardiology"),
        ("type_2_diabetes", "endocrinology"),
        ("acute_coronary_syndrome", "cardiology"),
        ("findrisc_high_risk", "general_practice"),
        ("framingham_risk", "general_practice"),
        ("routine_screening", "general_practice"),
        ("hypertension", "internal_medicine"),
        ("dyslipidemia", "internal_medicine"),
        ("hyperglycemia", "internal_medicine"),
        ("chronic_kidney_disease", "nephrology"),
        ("copd_exacerbation", "pulmonology"),
        ("cerebrovascular_tia", "neurology"),
        ("peptic_ulcer_gerd", "gastroenterology"),
        ("multisystem_syndrome", "internal_medicine"),
        ("primary_care", "general_practice"),
    ],
)
def test_specialty_mapping_supported_categories(category, expected_specialty):
    verdict = {
        "overall_outcome": "strong_consensus",
        "primary_diagnoses": [category],
        "global_epistemic_doubt_score": 0.1,
    }
    res = map_consensus_to_specialties(verdict)
    assert any(m.specialty_key == expected_specialty for m in res.matches)
    assert res.is_uncertain_consensus is False
    assert all(m.source_category == category for m in res.matches)


def test_specialty_mapping_multiple_unknown_missing_and_uncertain():
    # Multiple specialties
    multi = map_consensus_to_specialties(
        {
            "overall_outcome": "moderate_consensus",
            "primary_diagnoses": ["coronary_artery_disease"],
            "secondary_diagnoses": ["type_2_diabetes", "chronic_kidney_disease"],
            "global_epistemic_doubt_score": 0.15,
        }
    )
    keys = [m.specialty_key for m in multi.matches]
    assert keys[0] == "cardiology"
    assert set(keys) == {"cardiology", "endocrinology", "nephrology"}

    # Unknown and missing
    empty_res = map_consensus_to_specialties(None)
    assert empty_res.matches == []
    assert empty_res.is_uncertain_consensus is True

    unknown_res = map_consensus_to_specialties(
        {"overall_outcome": "strong_consensus", "primary_diagnoses": ["unrecognized_xyz"]}
    )
    assert unknown_res.matches == []
    assert unknown_res.unmatched_categories == ["unrecognized_xyz"]

    # Unresolved divergence with ONLY differential diagnoses -> no specialist referral
    uncertain_diff_only = map_consensus_to_specialties(
        {
            "overall_outcome": "unresolved_divergence",
            "differential_diagnoses": ["coronary_artery_disease"],
            "global_epistemic_doubt_score": 0.72,
        }
    )
    assert uncertain_diff_only.is_uncertain_consensus is True
    assert uncertain_diff_only.uncertainty_state == "unresolved_divergence"
    assert uncertain_diff_only.matches == []

    # Unresolved divergence WITH safety-critical diagnosis -> safety-critical referral NOT suppressed
    uncertain_safety = map_consensus_to_specialties(
        {
            "overall_outcome": "unresolved_divergence",
            "safety_critical_diagnoses": ["acute_coronary_syndrome"],
            "differential_diagnoses": ["gerd"],
            "global_epistemic_doubt_score": 0.72,
        }
    )
    assert uncertain_safety.is_uncertain_consensus is True
    assert uncertain_safety.uncertainty_state == "unresolved_divergence"
    assert [m.specialty_key for m in uncertain_safety.matches] == ["cardiology", "gastroenterology"]
    assert "Non-definitive" in uncertain_safety.matches[0].reason

    # Weak/partial consensus with primary diagnosis -> qualified match
    weak = map_consensus_to_specialties(
        {
            "overall_outcome": "weak_consensus",
            "primary_diagnoses": ["type_2_diabetes"],
            "global_epistemic_doubt_score": 0.30,
        }
    )
    assert weak.is_uncertain_consensus is True
    assert weak.uncertainty_state == "weak_consensus"
    assert [m.specialty_key for m in weak.matches] == ["endocrinology"]

    # High epistemic doubt even with strong_consensus
    high_doubt = map_consensus_to_specialties(
        {
            "overall_outcome": "strong_consensus",
            "primary_diagnoses": ["chronic_kidney_disease"],
            "global_epistemic_doubt_score": 0.65,
        }
    )
    assert high_doubt.is_uncertain_consensus is True
    assert high_doubt.uncertainty_state == "high_epistemic_doubt"
    assert [m.specialty_key for m in high_doubt.matches] == ["nephrology"]

    # Insufficient evidence with no confirmed primary/safety-critical findings -> honest no-match
    insuff = map_consensus_to_specialties(
        {
            "overall_outcome": "insufficient_evidence",
            "differential_diagnoses": ["coronary_artery_disease"],
            "global_epistemic_doubt_score": 0.85,
        }
    )
    assert insuff.is_uncertain_consensus is True
    assert insuff.uncertainty_state == "insufficient_evidence"
    assert insuff.matches == []


def test_emergency_detection_and_urgency_preservation():
    from app.doctors.recommendations import resolve_urgency_and_emergency

    # 1. Genuine emergency urgency
    urg, orig, is_emg, warn = resolve_urgency_and_emergency("emergent", {})
    assert urg == "emergent" and orig == "emergent" and is_emg is True and warn == EMERGENCY_CARE_WARNING

    # 2. Explicitly emergency-level active safety warning
    urg2, _, is_emg2, warn2 = resolve_urgency_and_emergency(
        "moderate",
        {"clinical_safety_warnings": [{"condition_name": "DKA", "level": "emergent", "lifecycle_state": "ACTIVE"}]},
    )
    assert urg2 == "moderate" and is_emg2 is True and warn2 == EMERGENCY_CARE_WARNING

    # 3. Safety-critical diagnosis WITHOUT emergency-level urgency or emergent warning -> NOT emergency
    urg3, _, is_emg3, warn3 = resolve_urgency_and_emergency(
        "urgent",
        {"safety_critical_diagnoses": ["Unstable Angina"], "clinical_safety_warnings": []},
    )
    assert urg3 == "urgent" and is_emg3 is False and warn3 is None

    # 4. Non-emergency urgent finding -> NOT emergency
    urg4, _, is_emg4, warn4 = resolve_urgency_and_emergency(
        "urgent",
        {"clinical_safety_warnings": [{"condition_name": "Hypertension", "level": "urgent", "lifecycle_state": "ACTIVE"}]},
    )
    assert urg4 == "urgent" and is_emg4 is False and warn4 is None

    # 5. Resolved / superseded emergent warnings (case-insensitive) -> NOT active emergency
    assert resolve_urgency_and_emergency(
        "routine",
        {"clinical_safety_warnings": [{"condition_name": "ACS", "level": "emergent", "lifecycle_state": "resolved"}]},
    )[2] is False
    assert resolve_urgency_and_emergency(
        "routine",
        {"clinical_safety_warnings": [{"condition_name": "ACS", "level": "emergent", "lifecycle_state": " Superseded "}]},
    )[2] is False
    # Missing lifecycle_state defaults safely to ACTIVE
    assert resolve_urgency_and_emergency(
        "routine",
        {"clinical_safety_warnings": [{"condition_name": "ACS", "level": "emergent"}]},
    )[2] is True

    # 6. Missing vs undetermined vs unsupported urgency preservation
    assert resolve_urgency_and_emergency(None, {})[:3] == ("missing", None, False)
    assert resolve_urgency_and_emergency("undetermined", {})[:3] == ("undetermined", "undetermined", False)
    assert resolve_urgency_and_emergency("priority_alpha", {})[:3] == ("unsupported", "priority_alpha", False)


def test_haversine_and_coordinate_validation():
    assert haversine_km(31.5204, 74.3587, 31.5204, 74.3587) == 0.0
    # Gulberg Lahore (31.5120, 74.3487) to Model Town Lahore (31.4839, 74.3257) ~ 3.8 km
    dist = haversine_km(31.5120, 74.3487, 31.4839, 74.3257)
    assert 3.0 <= dist <= 4.5

    assert compute_doctor_distance_km(31.5120, 74.3487, None, 74.3257) is None
    assert compute_doctor_distance_km(None, None, 31.5120, 74.3487) is None

    with pytest.raises(ValueError):
        validate_coordinates(91.0, 74.0)
    with pytest.raises(ValueError):
        validate_coordinates(31.5, -181.0)
    with pytest.raises(ValueError):
        validate_coordinates(float("nan"), 74.0)


def test_eligibility_and_no_synthetic_fallback(db_session):
    repo = DoctorRepository(db_session)
    # Seed synthetic, unverified, inactive, unavailable, and 1 eligible doctor
    repo.create(
        id="doc-eligible",
        name="Dr. Eligible Verified",
        specialty="Cardiology",
        hospital_clinic="Verified Heart Center",
        city="Lahore",
        area="Gulberg",
        latitude=31.5120,
        longitude=74.3487,
        rating=4.7,
        rating_count=20,
        is_active=True,
        is_verified=True,
        is_synthetic=False,
        is_available=True,
    )
    repo.create(
        id="doc-synthetic",
        name="Dr. Synthetic",
        specialty="Cardiology",
        hospital_clinic="Synthetic Clinic",
        city="Lahore",
        area="Gulberg",
        latitude=31.5120,
        longitude=74.3487,
        is_active=True,
        is_verified=True,
        is_synthetic=True,
        is_available=True,
    )
    repo.create(
        id="doc-unverified",
        name="Dr. Unverified",
        specialty="Cardiology",
        hospital_clinic="Unverified Clinic",
        city="Lahore",
        area="Gulberg",
        is_active=True,
        is_verified=False,
        is_synthetic=False,
        is_available=True,
    )
    repo.create(
        id="doc-inactive",
        name="Dr. Inactive",
        specialty="Cardiology",
        hospital_clinic="Inactive Clinic",
        city="Lahore",
        area="Gulberg",
        is_active=False,
        is_verified=True,
        is_synthetic=False,
        is_available=True,
    )
    repo.create(
        id="doc-unavailable",
        name="Dr. Unavailable",
        specialty="Cardiology",
        hospital_clinic="Unavailable Clinic",
        city="Lahore",
        area="Gulberg",
        is_active=True,
        is_verified=True,
        is_synthetic=False,
        is_available=False,
    )

    res = recommend_doctors_for_consensus(
        db_session,
        consensus_verdict={"overall_outcome": "strong_consensus", "primary_diagnoses": ["coronary_artery_disease"]},
        session_urgency="moderate",
    )
    assert res.total_eligible == 1
    assert [r.doctor.id for r in res.ranked_doctors] == ["doc-eligible"]
    assert res.disclaimer == MANDATORY_DISCLAIMER

    # Empty verified directory for Endocrinology -> honest empty result, no synthetic fallback
    repo.create(
        id="doc-endo-syn",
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
    endo_res = recommend_doctors_for_consensus(
        db_session,
        consensus_verdict={"overall_outcome": "strong_consensus", "primary_diagnoses": ["type_2_diabetes"]},
        session_urgency="routine",
    )
    assert endo_res.total_eligible == 1
    assert endo_res.matched_before_radius_filter == 0
    assert endo_res.total_matched_in_scope == 0
    assert endo_res.returned_count == 0
    assert endo_res.ranked_doctors == []


def test_ranking_priority_distance_bayesian_rating_and_ties(db_session):
    repo = DoctorRepository(db_session)
    # 1-review 5.0 vs 50-review 4.8 at same location & specialty
    assert bayesian_weighted_rating(4.8, 50) > bayesian_weighted_rating(5.0, 1)
    # Missing rating / 0 reviews gets neutral prior 3.5, not 0.0
    assert bayesian_weighted_rating(None, 0) == 3.5

    repo.create(
        id="doc-cardio-far",
        name="Dr. Cardio Far",
        specialty="Cardiology",
        hospital_clinic="Heart Center",
        city="Lahore",
        area="DHA",
        latitude=31.4622,
        longitude=74.4071,
        rating=4.9,
        rating_count=40,
        is_active=True,
        is_verified=True,
        is_synthetic=False,
        is_available=True,
    )
    repo.create(
        id="doc-cardio-near-1rev",
        name="Dr. Cardio Near 1Rev",
        specialty="Cardiology",
        hospital_clinic="Heart Center",
        city="Lahore",
        area="Gulberg",
        latitude=31.5120,
        longitude=74.3487,
        rating=5.0,
        rating_count=1,
        is_active=True,
        is_verified=True,
        is_synthetic=False,
        is_available=True,
    )
    repo.create(
        id="doc-cardio-near-50rev",
        name="Dr. Cardio Near 50Rev",
        specialty="Cardiology",
        hospital_clinic="Heart Center",
        city="Lahore",
        area="Gulberg",
        latitude=31.5120,
        longitude=74.3487,
        rating=4.8,
        rating_count=50,
        is_active=True,
        is_verified=True,
        is_synthetic=False,
        is_available=True,
    )
    repo.create(
        id="doc-cardio-nocoords",
        name="Dr. Cardio No Coords",
        specialty="Cardiology",
        hospital_clinic="Heart Center",
        city="Lahore",
        area="Model Town",
        latitude=None,
        longitude=None,
        rating=4.9,
        rating_count=100,
        is_active=True,
        is_verified=True,
        is_synthetic=False,
        is_available=True,
    )
    # Secondary specialty closer than primary
    repo.create(
        id="doc-endo-near",
        name="Dr. Endo Near",
        specialty="Endocrinology",
        hospital_clinic="Endo Center",
        city="Lahore",
        area="Gulberg",
        latitude=31.5120,
        longitude=74.3487,
        rating=5.0,
        rating_count=100,
        is_active=True,
        is_verified=True,
        is_synthetic=False,
        is_available=True,
    )

    res = recommend_doctors_for_consensus(
        db_session,
        consensus_verdict={
            "overall_outcome": "strong_consensus",
            "primary_diagnoses": ["coronary_artery_disease"],
            "secondary_diagnoses": ["type_2_diabetes"],
        },
        session_urgency="emergent",
        patient_lat=31.5120,
        patient_lng=74.3487,
        radius_km=15.0,
    )
    assert res.is_emergency is True
    assert res.emergency_warning == EMERGENCY_CARE_WARNING
    ordered_ids = [r.doctor.id for r in res.ranked_doctors]
    # Primary specialty first (ordered by distance then Bayesian rating), then secondary; no-coords excluded when coords supplied
    assert ordered_ids == [
        "doc-cardio-near-50rev",
        "doc-cardio-near-1rev",
        "doc-cardio-far",
        "doc-endo-near",
    ]
    assert "doc-cardio-nocoords" not in ordered_ids

    assert res.total_eligible == 5
    assert res.matched_before_radius_filter == 5
    assert res.total_matched_in_scope == 4
    assert res.returned_count == 4

    # Without coordinates, no fabricated distance is exposed and no-coords doctor is included
    no_coord_res = recommend_doctors_for_consensus(
        db_session,
        consensus_verdict={"overall_outcome": "strong_consensus", "primary_diagnoses": ["coronary_artery_disease"]},
        session_urgency="routine",
    )
    assert all(r.distance_km is None for r in no_coord_res.ranked_doctors)
    assert any(r.doctor.id == "doc-cardio-nocoords" for r in no_coord_res.ranked_doctors)
    assert no_coord_res.total_eligible == 5
    assert no_coord_res.matched_before_radius_filter == 4
    assert no_coord_res.total_matched_in_scope == 4

    # Pagination slices ranked list without altering order or total counts
    page_1 = recommend_doctors_for_consensus(
        db_session,
        consensus_verdict={
            "overall_outcome": "strong_consensus",
            "primary_diagnoses": ["coronary_artery_disease"],
            "secondary_diagnoses": ["type_2_diabetes"],
        },
        session_urgency="emergent",
        patient_lat=31.5120,
        patient_lng=74.3487,
        radius_km=15.0,
        offset=0,
        limit=2,
    )
    page_2 = recommend_doctors_for_consensus(
        db_session,
        consensus_verdict={
            "overall_outcome": "strong_consensus",
            "primary_diagnoses": ["coronary_artery_disease"],
            "secondary_diagnoses": ["type_2_diabetes"],
        },
        session_urgency="emergent",
        patient_lat=31.5120,
        patient_lng=74.3487,
        radius_km=15.0,
        offset=2,
        limit=2,
    )
    assert [r.doctor.id for r in page_1.ranked_doctors] + [r.doctor.id for r in page_2.ranked_doctors] == ordered_ids
    assert page_1.returned_count == 2 and page_2.returned_count == 2
    assert page_1.total_matched_in_scope == 4 and page_2.total_matched_in_scope == 4
    assert page_1.total_eligible == 5 and page_2.total_eligible == 5

