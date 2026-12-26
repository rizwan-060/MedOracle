"""SQLAlchemy 2.0 ORM models for MedOracle.

Defines all relational data entities:
- Users (authentication & identity)
- PatientProfiles (demographics & biometric measurements)
- MedicalHistories (chronic conditions, medications, family history)
- SymptomReports (patient-reported symptoms & severity)
- LabResults (biomarkers, test values, panel dates)
- AnalysisSessions (multi-agent analysis orchestration lifecycle)
- AgentOutputs (structured findings and confidence from individual agents)
- RiskResults (calculated quantitative risk scores & stratifications)
- Doctors (specialty referral directory)
- TrainedModels (serialized ML model registry entries)
"""

import re
import uuid
from datetime import datetime, timezone
from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Column,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    UniqueConstraint,
    JSON,
    String,
    Text,
)
from sqlalchemy.orm import relationship, validates

from app.database.session import Base


def generate_uuid() -> str:
    """Generate a RFC 4122 v4 UUID string."""
    return str(uuid.uuid4())


def utc_now() -> datetime:
    """Return current UTC datetime with timezone awareness."""
    return datetime.now(timezone.utc)


def normalize_specialty_name(value: Optional[str]) -> str:
    """Normalize a medical specialty string into a canonical lowercase underscore key."""
    cleaned = (value or "").strip().lower()
    return re.sub(r"[^a-z0-9]+", "_", cleaned).strip("_")


class User(Base):
    """User account model for authentication and data tenancy."""

    __tablename__ = "users"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    email = Column(String(255), unique=True, nullable=False, index=True)
    hashed_password = Column(String(255), nullable=False)
    full_name = Column(String(255), nullable=False)
    is_active = Column(Boolean, default=True, nullable=False)
    is_verified = Column(Boolean, default=False, nullable=False)
    role = Column(String(30), default="patient", nullable=False, index=True)
    is_admin = Column(Boolean, default=False, nullable=False, index=True)
    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationships
    patient_profile = relationship(
        "PatientProfile",
        back_populates="user",
        uselist=False,
        cascade="all, delete-orphan",
    )
    medical_histories = relationship(
        "MedicalHistory",
        back_populates="user",
        cascade="all, delete-orphan",
    )
    symptom_reports = relationship(
        "SymptomReport",
        back_populates="user",
        cascade="all, delete-orphan",
    )
    lab_results = relationship(
        "LabResult",
        back_populates="user",
        cascade="all, delete-orphan",
    )
    analysis_sessions = relationship(
        "AnalysisSession",
        back_populates="user",
        cascade="all, delete-orphan",
    )
    risk_results = relationship(
        "RiskResult",
        back_populates="user",
        cascade="all, delete-orphan",
    )
    diagnostic_feedbacks = relationship(
        "DiagnosticFeedback",
        back_populates="user",
        cascade="all, delete-orphan",
    )


class PatientProfile(Base):
    """Demographics, physical measurements, and baseline health profile."""

    __tablename__ = "patient_profiles"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    user_id = Column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), unique=True, nullable=False, index=True
    )
    date_of_birth = Column(Date, nullable=True)
    gender = Column(String(20), nullable=True)  # "male", "female", "other"
    height_cm = Column(Float, nullable=True)
    weight_kg = Column(Float, nullable=True)
    waist_circumference_cm = Column(Float, nullable=True)
    smoking_status = Column(String(30), nullable=True)  # "never", "former", "current_smoker"
    activity_level = Column(String(30), nullable=True)  # "sedentary", "low", "moderate", "high"
    blood_group = Column(String(10), nullable=True)
    sleep_hours = Column(Float, nullable=True)
    daily_fruit_veg_intake = Column(Boolean, nullable=True)
    stress_level = Column(String(20), nullable=True)  # "low", "moderate", "high"
    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationship
    user = relationship("User", back_populates="patient_profile")


class MedicalHistory(Base):
    """Longitudinal personal medical conditions, surgeries, medications, and hereditary risk."""

    __tablename__ = "medical_histories"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    user_id = Column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    chronic_conditions = Column(JSON, default=list, nullable=False)
    past_surgeries = Column(JSON, default=list, nullable=False)
    current_medications = Column(JSON, default=list, nullable=False)
    allergies = Column(JSON, default=list, nullable=False)
    family_history = Column(JSON, default=list, nullable=False)
    notes = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationship
    user = relationship("User", back_populates="medical_histories")


class SymptomReport(Base):
    """Patient-reported symptoms, perceived severity, and contextual annotations."""

    __tablename__ = "symptom_reports"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    user_id = Column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    reported_text = Column(Text, nullable=False)
    duration_days = Column(Integer, nullable=True)
    severity_self_rating = Column(Integer, nullable=True)  # 1 to 10 scale
    body_locations = Column(JSON, default=list, nullable=False)
    triggers = Column(JSON, default=list, nullable=False)
    structured_symptoms = Column(JSON, default=list, nullable=False)
    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationship
    user = relationship("User", back_populates="symptom_reports")


class LabResult(Base):
    """Biomarkers, metabolic panel values, and clinical laboratory metrics."""

    __tablename__ = "lab_results"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    user_id = Column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    test_date = Column(Date, nullable=False)
    lab_name = Column(String(255), nullable=True)
    biomarkers = Column(JSON, nullable=False)  # Map of biomarker name -> numeric/text value
    notes = Column(Text, nullable=True)

    # Scanned report & Multimodal OCR document tracking
    document_url = Column(String(500), nullable=True)  # URL or relative file path to uploaded scan/PDF
    document_type = Column(String(50), default="manual_entry", nullable=False)  # "manual_entry", "scanned_image", "pdf_report"
    ocr_raw_text = Column(Text, nullable=True)  # Full raw extracted text preserved for clinical audit
    ocr_confidence = Column(Float, nullable=True)  # Average OCR extraction confidence (0.0 to 100.0)
    is_verified = Column(Boolean, default=False, nullable=False)  # Clinician or patient verified flag

    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationship
    user = relationship("User", back_populates="lab_results")


class AnalysisSession(Base):
    """Orchestration session for the multi-agent pipeline and consensus debate."""

    __tablename__ = "analysis_sessions"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    user_id = Column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    symptom_report_id = Column(
        String(36), ForeignKey("symptom_reports.id", ondelete="SET NULL"), nullable=True, index=True
    )
    status = Column(
        String(30), default="pending", nullable=False, index=True
    )  # "pending", "running", "completed", "failed"
    current_phase = Column(
        String(50), default="queued", nullable=False
    )  # "queued", "agent_analysis", "risk_calculation", "consensus_debate", "completed", "failed"
    progress_percent = Column(Integer, default=0, nullable=False)

    # Triage and Consensus Metrics
    urgency_level = Column(
        String(30), default="routine", nullable=False
    )  # "routine", "moderate", "urgent", "emergency"
    consensus_score = Column(Float, nullable=True)  # Weighted consensus agreement score (0.0 to 100.0)
    debate_rounds_count = Column(Integer, default=1, nullable=False)  # Total debate rounds conducted
    has_minority_dissent = Column(Boolean, default=False, nullable=False)  # Minority opinion preserved

    # Multi-agent results
    consensus_verdict = Column(JSON, nullable=True)
    debate_summary = Column(JSON, nullable=True)
    disease_trajectory = Column(JSON, nullable=True)
    counterfactuals = Column(JSON, nullable=True)
    reasoning_graph = Column(JSON, nullable=True)
    reasoning_graph_version = Column(String(20), nullable=True)
    reasoning_graph_source_hash = Column(String(64), nullable=True)
    reasoning_graph_updated_at = Column(DateTime(timezone=True), nullable=True)
    recommended_specialty = Column(String(100), nullable=True)
    doctor_recommendations = Column(JSON, default=list, nullable=False)  # Matched specialist referrals
    error_message = Column(Text, nullable=True)
    completed_at = Column(DateTime(timezone=True), nullable=True)

    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationships
    user = relationship("User", back_populates="analysis_sessions")
    symptom_report = relationship("SymptomReport")
    agent_outputs = relationship(
        "AgentOutput",
        back_populates="analysis_session",
        cascade="all, delete-orphan",
    )
    risk_results = relationship(
        "RiskResult",
        back_populates="analysis_session",
        cascade="all, delete-orphan",
    )
    persisted_debate_events = relationship(
        "DebateEventRecord",
        back_populates="analysis_session",
        cascade="all, delete-orphan",
    )


class AgentOutput(Base):
    """Structured output record from an individual specialized agent in a session."""

    __tablename__ = "agent_outputs"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    analysis_session_id = Column(
        String(36), ForeignKey("analysis_sessions.id", ondelete="CASCADE"), nullable=False, index=True
    )
    agent_role = Column(
        String(50), nullable=False, index=True
    )  # "symptom_agent", "medical_history_agent", "laboratory_agent", "risk_prediction_agent", "consensus_agent", "explainability_agent"
    round_number = Column(
        Integer, default=1, nullable=False, index=True
    )  # Debate round (1: initial findings, 2: challenge round, 3: recalibration)
    target_agent_role = Column(
        String(50), nullable=True
    )  # Opposing agent challenged during debate round
    findings = Column(Text, nullable=False)
    confidence = Column(Float, nullable=False)  # 0.0 to 100.0
    confidence_delta = Column(
        Float, default=0.0, nullable=False
    )  # Confidence score adjustment following challenge round
    reasoning_chain = Column(JSON, default=list, nullable=False)
    evidence = Column(JSON, default=list, nullable=False)
    challenges = Column(JSON, default=list, nullable=False)
    metadata_payload = Column(JSON, default=dict, nullable=False)

    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationship
    analysis_session = relationship("AnalysisSession", back_populates="agent_outputs")


class RiskResult(Base):
    """Quantitative risk calculations computed by clinical equations or ML models."""

    __tablename__ = "risk_results"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    analysis_session_id = Column(
        String(36), ForeignKey("analysis_sessions.id", ondelete="SET NULL"), nullable=True, index=True
    )
    user_id = Column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    model_name = Column(String(100), nullable=False)
    model_type = Column(
        String(30), nullable=False
    )  # "clinical_formula", "machine_learning", "ensemble"
    risk_score = Column(Float, nullable=False)
    risk_category = Column(String(50), nullable=False)  # "low", "moderate", "high", "very_high"
    horizon = Column(String(30), nullable=True)  # "10_year", "30_day", "6_month", "1_year"
    input_parameters = Column(JSON, nullable=False)
    missing_or_assumed = Column(JSON, default=list, nullable=False)
    disclaimer = Column(Text, nullable=False)

    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationships
    analysis_session = relationship("AnalysisSession", back_populates="risk_results")
    user = relationship("User", back_populates="risk_results")


class Doctor(Base):
    """Doctor and clinic directory for clinical second opinion recommendations."""

    __tablename__ = "doctors"
    __table_args__ = (
        CheckConstraint(
            "latitude IS NULL OR (latitude >= -90.0 AND latitude <= 90.0)",
            name="ck_doctors_latitude_range",
        ),
        CheckConstraint(
            "longitude IS NULL OR (longitude >= -180.0 AND longitude <= 180.0)",
            name="ck_doctors_longitude_range",
        ),
        CheckConstraint(
            "rating >= 0.0 AND rating <= 5.0",
            name="ck_doctors_rating_range",
        ),
        CheckConstraint(
            "rating_count >= 0",
            name="ck_doctors_rating_count_non_negative",
        ),
    )

    id = Column(String(36), primary_key=True, default=generate_uuid)
    name = Column(String(255), nullable=False)
    specialty = Column(String(100), nullable=False, index=True)
    specialty_normalized = Column(String(100), nullable=False, default="", index=True)
    sub_specialty = Column(String(100), nullable=True)
    qualification = Column(String(255), nullable=True)  # e.g., "MBBS, FCPS (Cardiology)", "MD, FACP"
    experience_years = Column(Integer, nullable=True)  # Years of clinical experience
    hospital_clinic = Column(String(255), nullable=False)
    city = Column(String(100), nullable=False, index=True)
    area = Column(String(150), nullable=False, index=True)
    address = Column(Text, nullable=True)
    contact_phone = Column(String(50), nullable=True)
    contact_email = Column(String(100), nullable=True)
    consultation_fee = Column(Float, nullable=True)  # Consultation fee in PKR / local currency
    available_days = Column(JSON, default=list, nullable=False)  # e.g., ["Monday", "Wednesday", "Friday"]
    latitude = Column(Float, nullable=True)
    longitude = Column(Float, nullable=True)
    rating = Column(Float, default=5.0, nullable=False)
    rating_count = Column(Integer, default=0, nullable=False)
    # Static directory flag indicating general referral acceptance; NOT live appointment availability.
    is_available = Column(Boolean, default=True, nullable=False)

    # Provenance & verification metadata
    record_source = Column(String(100), default="manual", nullable=False)
    is_verified = Column(Boolean, default=False, nullable=False, index=True)
    is_synthetic = Column(Boolean, default=False, nullable=False, index=True)
    last_verified_at = Column(DateTime(timezone=True), nullable=True)
    # Directory lifecycle status (soft-disable without deleting historical references).
    is_active = Column(Boolean, default=True, nullable=False, index=True)

    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )

    @validates("specialty")
    def _validate_specialty(self, key: str, value: str) -> str:
        cleaned = (value or "").strip()
        if not cleaned:
            raise ValueError("specialty must be a non-empty string")
        self.specialty_normalized = normalize_specialty_name(cleaned)
        return cleaned

    @validates("latitude")
    def _validate_latitude(self, key: str, value: float | None) -> float | None:
        if value is not None and not (-90.0 <= float(value) <= 90.0):
            raise ValueError(f"latitude must be between -90.0 and 90.0, got {value}")
        return float(value) if value is not None else None

    @validates("longitude")
    def _validate_longitude(self, key: str, value: float | None) -> float | None:
        if value is not None and not (-180.0 <= float(value) <= 180.0):
            raise ValueError(f"longitude must be between -180.0 and 180.0, got {value}")
        return float(value) if value is not None else None


class TrainedModel(Base):
    """Model registry cataloging trained machine learning model artifacts."""

    __tablename__ = "trained_models"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    name = Column(String(100), nullable=False, index=True)
    version = Column(String(30), nullable=False)
    target_disease = Column(String(100), nullable=False)
    algorithm = Column(String(100), nullable=False)
    dataset_source = Column(String(100), nullable=False)
    artifact_path = Column(String(255), nullable=False)
    metrics = Column(JSON, nullable=False)
    feature_names = Column(JSON, nullable=False)
    is_active = Column(Boolean, default=True, nullable=False)

    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )


class DiagnosticFeedback(Base):
    """Clinician-verified diagnostic ground truth for active learning continuous retraining."""

    __tablename__ = "diagnostic_feedbacks"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    user_id = Column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    analysis_session_id = Column(
        String(36), ForeignKey("analysis_sessions.id", ondelete="SET NULL"), nullable=True, index=True
    )
    target_disease = Column(String(50), nullable=False, index=True)  # "cardio", "diabetes", "symptoms"
    features = Column(JSON, nullable=False)
    ground_truth_label = Column(String(100), nullable=False)
    predicted_label = Column(String(100), nullable=True)
    confidence_at_prediction = Column(Float, nullable=True)
    clinician_notes = Column(Text, nullable=True)
    is_used_for_retraining = Column(Boolean, default=False, nullable=False)

    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at = Column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationships
    user = relationship("User", back_populates="diagnostic_feedbacks")
    analysis_session = relationship("AnalysisSession")


class DebateEventRecord(Base):
    """Durable PostgreSQL event log for Step 12.5 live agent debate SSE streaming & replay."""

    __tablename__ = "debate_events"
    __table_args__ = (
        UniqueConstraint("session_id", "sequence_number", name="uq_debate_events_session_seq"),
        Index("ix_debate_events_session_seq", "session_id", "sequence_number"),
    )

    id = Column(String(36), primary_key=True, default=generate_uuid)
    session_id = Column(
        String(36), ForeignKey("analysis_sessions.id", ondelete="CASCADE"), nullable=False, index=True
    )
    schema_version = Column(String(20), default="1.0.0", nullable=False)
    sequence_number = Column(Integer, nullable=False)
    event_type = Column(String(64), nullable=False, index=True)
    agent_role = Column(String(64), nullable=True)
    target_agent_role = Column(String(64), nullable=True)
    round_number = Column(Integer, nullable=True)
    claim_id = Column(String(64), nullable=True)
    status = Column(String(32), default="info", nullable=False)
    evidence_references = Column(JSON, default=list, nullable=False)
    payload = Column(JSON, default=dict, nullable=False)
    event_metadata = Column(JSON, default=dict, nullable=False)
    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)

    # Relationship
    analysis_session = relationship("AnalysisSession", back_populates="persisted_debate_events")


class DiseaseTrajectoryForecast(Base):
    """Persisted disease trajectory forecast record with provenance, horizon projections, and uncertainty."""

    __tablename__ = "disease_trajectory_forecasts"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    user_id = Column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    analysis_session_id = Column(
        String(36), ForeignKey("analysis_sessions.id", ondelete="SET NULL"), nullable=True, index=True
    )
    model_version = Column(String(100), nullable=False)
    model_type = Column(String(60), nullable=False)
    disease_domain = Column(String(50), default="cardiovascular", nullable=False)
    overall_direction = Column(String(30), nullable=False)
    current_risk_percent = Column(Float, nullable=True)
    epistemic_doubt_score = Column(Float, default=0.0, nullable=False)
    forecast_payload = Column(JSON, nullable=False)
    input_evidence_refs = Column(JSON, default=list, nullable=False)
    safety_warnings_preserved = Column(JSON, default=list, nullable=False)

    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)

    # Relationships
    observations = relationship(
        "TrajectoryOutcomeObservation",
        back_populates="forecast",
        cascade="all, delete-orphan",
    )


class TrajectoryOutcomeObservation(Base):
    """Subsequent observed clinical outcome recorded against an earlier trajectory forecast."""

    __tablename__ = "trajectory_outcome_observations"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    forecast_id = Column(
        String(36), ForeignKey("disease_trajectory_forecasts.id", ondelete="CASCADE"), nullable=False, index=True
    )
    user_id = Column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    observed_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)
    actual_outcome_label = Column(Integer, nullable=True)  # 0 or 1
    observed_risk_percent = Column(Float, nullable=True)
    observed_biomarkers = Column(JSON, default=dict, nullable=False)
    notes = Column(Text, nullable=True)

    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)

    # Relationships
    forecast = relationship("DiseaseTrajectoryForecast", back_populates="observations")


class CounterfactualScenarioRecord(Base):
    """Persisted hypothetical counterfactual lifestyle scenario anchored to a baseline trajectory."""

    __tablename__ = "counterfactual_scenarios"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    user_id = Column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    baseline_forecast_id = Column(
        String(36), ForeignKey("disease_trajectory_forecasts.id", ondelete="SET NULL"), nullable=True, index=True
    )
    analysis_session_id = Column(
        String(36), ForeignKey("analysis_sessions.id", ondelete="SET NULL"), nullable=True, index=True
    )
    disease_domain = Column(String(50), default="cardiovascular", nullable=False)
    status = Column(String(40), nullable=False)
    model_version = Column(String(100), nullable=False)
    epistemic_doubt_score = Column(Float, default=0.0, nullable=False)
    interventions_input = Column(JSON, default=list, nullable=False)
    scenario_payload = Column(JSON, nullable=False)

    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False)


class AdminAuditLog(Base):
    """Immutable append-only audit trail for administrative actions (Step 16.1)."""

    __tablename__ = "admin_audit_logs"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    admin_user_id = Column(
        String(36), ForeignKey("users.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    action = Column(String(100), nullable=False, index=True)
    target_type = Column(String(100), nullable=False, index=True)
    target_id = Column(String(100), nullable=True, index=True)
    details = Column(JSON, default=dict, nullable=False)
    outcome = Column(String(20), default="success", nullable=False)
    created_at = Column(DateTime(timezone=True), default=utc_now, nullable=False, index=True)

    admin_user = relationship("User")

