"""Database repository implementations for MedOracle.

Encapsulates all database persistence operations using SQLAlchemy 2.0 select/insert/update
constructs, strictly preventing raw SQL string concatenation.
"""

from typing import Any, Dict, List, Optional
from sqlalchemy import func, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.cache import CacheManager
from app.database.models import (
    AgentOutput,
    AnalysisSession,
    CounterfactualScenarioRecord,
    DebateEventRecord,
    DiseaseTrajectoryForecast,
    Doctor,
    DiagnosticFeedback,
    LabResult,
    MedicalHistory,
    PatientProfile,
    RiskResult,
    SymptomReport,
    TrajectoryOutcomeObservation,
    TrainedModel,
    User,
)


class UserRepository:
    """Data access repository for User accounts with high-speed JWT identity caching."""

    def __init__(self, db: Session, cache: Optional[CacheManager] = None):
        self.db = db
        self.cache = cache or CacheManager.get_instance()

    def get_by_id(self, user_id: str) -> Optional[User]:
        cache_key = self.cache.build_key("db", "user", user_id)
        cached = self.cache.get_model(cache_key, User)
        if cached is not None:
            return cached

        stmt = select(User).where(User.id == user_id)
        user = self.db.scalars(stmt).first()
        if user is not None:
            self.cache.set_model(cache_key, user, ttl=300)
        return user

    def get_by_email(self, email: str) -> Optional[User]:
        stmt = select(User).where(User.email == email.lower())
        return self.db.scalars(stmt).first()

    def create(self, email: str, hashed_password: str, full_name: str) -> User:
        user = User(
            email=email.lower(),
            hashed_password=hashed_password,
            full_name=full_name,
        )
        self.db.add(user)
        self.db.commit()
        self.db.refresh(user)
        return user


class PatientProfileRepository:
    """Data access repository for patient demographic and biometric profiles with Redis/Memory caching."""

    def __init__(self, db: Session, cache: Optional[CacheManager] = None):
        self.db = db
        self.cache = cache or CacheManager.get_instance()

    def get_by_user_id(self, user_id: str) -> Optional[PatientProfile]:
        cache_key = self.cache.build_key("db", "patient_profile", user_id)
        cached = self.cache.get_model(cache_key, PatientProfile)
        if cached is not None:
            return cached

        stmt = select(PatientProfile).where(PatientProfile.user_id == user_id)
        profile = self.db.scalars(stmt).first()
        if profile is not None:
            self.cache.set_model(cache_key, profile)
        return profile

    def create_or_update(self, user_id: str, **kwargs) -> PatientProfile:
        stmt = select(PatientProfile).where(PatientProfile.user_id == user_id)
        profile = self.db.scalars(stmt).first()
        if not profile:
            profile = PatientProfile(user_id=user_id, **kwargs)
            self.db.add(profile)
        else:
            for key, val in kwargs.items():
                if val is not None and hasattr(profile, key):
                    setattr(profile, key, val)
        self.db.commit()
        self.db.refresh(profile)

        # Invalidate cache on write/update
        cache_key = self.cache.build_key("db", "patient_profile", user_id)
        self.cache.delete(cache_key)
        return profile


class MedicalHistoryRepository:
    """Data access repository for personal medical conditions, surgeries, and family history."""

    def __init__(self, db: Session, cache: Optional[CacheManager] = None):
        self.db = db
        self.cache = cache or CacheManager.get_instance()

    def get_latest_by_user_id(self, user_id: str) -> Optional[MedicalHistory]:
        cache_key = self.cache.build_key("db", "medical_history_latest", user_id)
        cached = self.cache.get_model(cache_key, MedicalHistory)
        if cached is not None:
            return cached

        stmt = (
            select(MedicalHistory)
            .where(MedicalHistory.user_id == user_id)
            .order_by(MedicalHistory.created_at.desc())
        )
        history = self.db.scalars(stmt).first()
        if history is not None:
            self.cache.set_model(cache_key, history)
        return history

    def create(self, user_id: str, **kwargs) -> MedicalHistory:
        history = MedicalHistory(user_id=user_id, **kwargs)
        self.db.add(history)
        self.db.commit()
        self.db.refresh(history)

        # Invalidate cache on new record
        self.cache.delete(self.cache.build_key("db", "medical_history_latest", user_id))
        return history

    def update(self, history_id: str, user_id: str, **kwargs) -> Optional[MedicalHistory]:
        stmt = select(MedicalHistory).where(
            MedicalHistory.id == history_id, MedicalHistory.user_id == user_id
        )
        history = self.db.scalars(stmt).first()
        if not history:
            return None
        for key, val in kwargs.items():
            if val is not None and hasattr(history, key):
                setattr(history, key, val)
        self.db.commit()
        self.db.refresh(history)

        # Invalidate cache on update
        self.cache.delete(self.cache.build_key("db", "medical_history_latest", user_id))
        return history

    def create_or_update(self, user_id: str, **kwargs) -> MedicalHistory:
        stmt = (
            select(MedicalHistory)
            .where(MedicalHistory.user_id == user_id)
            .order_by(MedicalHistory.created_at.desc())
        )
        history = self.db.scalars(stmt).first()
        if not history:
            history = MedicalHistory(user_id=user_id, **kwargs)
            self.db.add(history)
        else:
            for key, val in kwargs.items():
                if val is not None and hasattr(history, key):
                    setattr(history, key, val)
        self.db.commit()
        self.db.refresh(history)

        # Invalidate cache
        self.cache.delete(self.cache.build_key("db", "medical_history_latest", user_id))
        return history


class SymptomReportRepository:
    """Data access repository for patient symptom reporting."""

    def __init__(self, db: Session, cache: Optional[CacheManager] = None):
        self.db = db
        self.cache = cache or CacheManager.get_instance()

    def get_by_id(self, report_id: str, user_id: Optional[str] = None) -> Optional[SymptomReport]:
        stmt = select(SymptomReport).where(SymptomReport.id == report_id)
        if user_id:
            stmt = stmt.where(SymptomReport.user_id == user_id)
        return self.db.scalars(stmt).first()

    def list_by_user_id(self, user_id: str, limit: int = 50) -> List[SymptomReport]:
        cache_key = self.cache.build_key("db", "symptoms_list", user_id, str(limit))
        cached = self.cache.get_model_list(cache_key, SymptomReport)
        if cached is not None:
            return cached

        stmt = (
            select(SymptomReport)
            .where(SymptomReport.user_id == user_id)
            .order_by(SymptomReport.created_at.desc())
            .limit(limit)
        )
        reports = list(self.db.scalars(stmt).all())
        if reports:
            self.cache.set_model_list(cache_key, reports)
        return reports

    def create(self, user_id: str, reported_text: str, **kwargs) -> SymptomReport:
        report = SymptomReport(user_id=user_id, reported_text=reported_text, **kwargs)
        self.db.add(report)
        self.db.commit()
        self.db.refresh(report)

        # Invalidate symptom list cache pattern for this user
        self.cache.delete_pattern(self.cache.build_key("db", "symptoms_list", user_id, "*"))
        return report

    def delete(self, report_id: str, user_id: str) -> bool:
        report = self.get_by_id(report_id, user_id=user_id)
        if not report:
            return False
        self.db.delete(report)
        self.db.commit()

        # Invalidate symptom list cache pattern for this user
        self.cache.delete_pattern(self.cache.build_key("db", "symptoms_list", user_id, "*"))
        return True


class LabResultRepository:
    """Data access repository for clinical laboratory test results."""

    def __init__(self, db: Session, cache: Optional[CacheManager] = None):
        self.db = db
        self.cache = cache or CacheManager.get_instance()

    def get_by_id(self, lab_id: str, user_id: Optional[str] = None) -> Optional[LabResult]:
        stmt = select(LabResult).where(LabResult.id == lab_id)
        if user_id:
            stmt = stmt.where(LabResult.user_id == user_id)
        return self.db.scalars(stmt).first()

    def get_latest_by_user_id(self, user_id: str) -> Optional[LabResult]:
        cache_key = self.cache.build_key("db", "lab_result_latest", user_id)
        cached = self.cache.get_model(cache_key, LabResult)
        if cached is not None:
            return cached

        stmt = (
            select(LabResult)
            .where(LabResult.user_id == user_id)
            .order_by(LabResult.test_date.desc(), LabResult.created_at.desc())
        )
        lab = self.db.scalars(stmt).first()
        if lab is not None:
            self.cache.set_model(cache_key, lab)
        return lab

    def list_by_user_id(self, user_id: str, limit: int = 50) -> List[LabResult]:
        cache_key = self.cache.build_key("db", "labs_list", user_id, str(limit))
        cached = self.cache.get_model_list(cache_key, LabResult)
        if cached is not None:
            return cached

        stmt = (
            select(LabResult)
            .where(LabResult.user_id == user_id)
            .order_by(LabResult.test_date.desc())
            .limit(limit)
        )
        labs = list(self.db.scalars(stmt).all())
        if labs:
            self.cache.set_model_list(cache_key, labs)
        return labs

    def create(self, user_id: str, **kwargs) -> LabResult:
        lab = LabResult(user_id=user_id, **kwargs)
        self.db.add(lab)
        self.db.commit()
        self.db.refresh(lab)

        # Invalidate latest lab and lab list cache
        self.cache.delete(self.cache.build_key("db", "lab_result_latest", user_id))
        self.cache.delete_pattern(self.cache.build_key("db", "labs_list", user_id, "*"))
        return lab

    def delete(self, lab_id: str, user_id: str) -> bool:
        lab = self.get_by_id(lab_id, user_id=user_id)
        if not lab:
            return False
        self.db.delete(lab)
        self.db.commit()

        # Invalidate latest lab and lab list cache
        self.cache.delete(self.cache.build_key("db", "lab_result_latest", user_id))
        self.cache.delete_pattern(self.cache.build_key("db", "labs_list", user_id, "*"))
        return True


class AnalysisSessionRepository:
    """Data access repository for multi-agent analysis sessions."""

    def __init__(self, db: Session):
        self.db = db

    def get_by_id(self, session_id: str, user_id: Optional[str] = None) -> Optional[AnalysisSession]:
        stmt = select(AnalysisSession).where(AnalysisSession.id == session_id)
        if user_id:
            stmt = stmt.where(AnalysisSession.user_id == user_id)
        return self.db.scalars(stmt).first()

    def list_by_user_id(self, user_id: str, limit: int = 20) -> List[AnalysisSession]:
        stmt = (
            select(AnalysisSession)
            .where(AnalysisSession.user_id == user_id)
            .order_by(AnalysisSession.created_at.desc())
            .limit(limit)
        )
        return list(self.db.scalars(stmt).all())

    def create(self, user_id: str, symptom_report_id: Optional[str] = None, **kwargs) -> AnalysisSession:
        session = AnalysisSession(
            user_id=user_id,
            symptom_report_id=symptom_report_id,
            status=kwargs.pop("status", "pending"),
            current_phase=kwargs.pop("current_phase", "queued"),
            progress_percent=kwargs.pop("progress_percent", 0),
            **kwargs,
        )
        self.db.add(session)
        self.db.commit()
        self.db.refresh(session)
        return session

    def update_status(
        self,
        session_id: str,
        status: str,
        current_phase: str,
        progress_percent: int,
        error_message: Optional[str] = None,
    ) -> Optional[AnalysisSession]:
        session = self.get_by_id(session_id)
        if not session:
            return None
        session.status = status
        session.current_phase = current_phase
        session.progress_percent = progress_percent
        if error_message:
            session.error_message = error_message
        self.db.commit()
        self.db.refresh(session)
        return session

    def update_results(self, session_id: str, **kwargs) -> Optional[AnalysisSession]:
        session = self.get_by_id(session_id)
        if not session:
            return None
        for key, val in kwargs.items():
            if hasattr(session, key):
                setattr(session, key, val)
        self.db.commit()
        self.db.refresh(session)
        return session


class AgentOutputRepository:
    """Data access repository for individual agent output logs."""

    def __init__(self, db: Session):
        self.db = db

    def create(
        self,
        analysis_session_id: str,
        agent_role: str,
        findings: str,
        confidence: float,
        reasoning_chain: Optional[List[str]] = None,
        evidence: Optional[List[str]] = None,
        challenges: Optional[List[str]] = None,
        metadata_payload: Optional[Dict[str, Any]] = None,
        round_number: int = 1,
        target_agent_role: Optional[str] = None,
        confidence_delta: float = 0.0,
        **kwargs,
    ) -> AgentOutput:
        output = AgentOutput(
            analysis_session_id=analysis_session_id,
            agent_role=agent_role,
            findings=findings,
            confidence=confidence,
            reasoning_chain=reasoning_chain or [],
            evidence=evidence or [],
            challenges=challenges or [],
            metadata_payload=metadata_payload or {},
            round_number=round_number,
            target_agent_role=target_agent_role,
            confidence_delta=confidence_delta,
            **kwargs,
        )
        self.db.add(output)
        self.db.commit()
        self.db.refresh(output)
        return output

    def list_by_session_id(self, analysis_session_id: str) -> List[AgentOutput]:
        stmt = (
            select(AgentOutput)
            .where(AgentOutput.analysis_session_id == analysis_session_id)
            .order_by(AgentOutput.created_at.asc())
        )
        return list(self.db.scalars(stmt).all())


class RiskResultRepository:
    """Data access repository for quantitative clinical & ML risk scores."""

    def __init__(self, db: Session):
        self.db = db

    def create(
        self,
        user_id: str,
        model_name: str,
        model_type: str,
        risk_score: float,
        risk_category: str,
        input_parameters: Dict[str, Any],
        disclaimer: str,
        analysis_session_id: Optional[str] = None,
        horizon: Optional[str] = None,
        missing_or_assumed: Optional[List[str]] = None,
    ) -> RiskResult:
        result = RiskResult(
            user_id=user_id,
            analysis_session_id=analysis_session_id,
            model_name=model_name,
            model_type=model_type,
            risk_score=risk_score,
            risk_category=risk_category,
            horizon=horizon,
            input_parameters=input_parameters,
            missing_or_assumed=missing_or_assumed or [],
            disclaimer=disclaimer,
        )
        self.db.add(result)
        self.db.commit()
        self.db.refresh(result)
        return result

    def list_by_user_id(self, user_id: str, limit: int = 50) -> List[RiskResult]:
        stmt = (
            select(RiskResult)
            .where(RiskResult.user_id == user_id)
            .order_by(RiskResult.created_at.desc())
            .limit(limit)
        )
        return list(self.db.scalars(stmt).all())


class DoctorRepository:
    """Data access repository for the doctor and specialist referral directory."""

    def __init__(self, db: Session):
        self.db = db

    def get_by_id(self, doctor_id: str) -> Optional[Doctor]:
        stmt = select(Doctor).where(Doctor.id == doctor_id)
        return self.db.scalars(stmt).first()

    def search_by_specialty(
        self, specialty: str, city: Optional[str] = None, limit: int = 10
    ) -> List[Doctor]:
        stmt = select(Doctor).where(Doctor.is_available.is_(True))
        if specialty:
            stmt = stmt.where(Doctor.specialty.ilike(f"%{specialty}%"))
        if city:
            stmt = stmt.where(Doctor.city.ilike(f"%{city}%"))
        stmt = stmt.order_by(Doctor.rating.desc()).limit(limit)
        return list(self.db.scalars(stmt).all())

    def create(self, **kwargs) -> Doctor:
        doctor = Doctor(**kwargs)
        self.db.add(doctor)
        self.db.commit()
        self.db.refresh(doctor)
        return doctor


class TrainedModelRepository:
    """Data access repository for the trained ML model registry."""

    def __init__(self, db: Session):
        self.db = db

    def get_active_by_name(self, name: str) -> Optional[TrainedModel]:
        stmt = (
            select(TrainedModel)
            .where(TrainedModel.name == name, TrainedModel.is_active.is_(True))
            .order_by(TrainedModel.created_at.desc())
        )
        return self.db.scalars(stmt).first()

    def list_active(self) -> List[TrainedModel]:
        stmt = (
            select(TrainedModel)
            .where(TrainedModel.is_active.is_(True))
            .order_by(TrainedModel.created_at.desc())
        )
        return list(self.db.scalars(stmt).all())

    def register_model(self, **kwargs) -> TrainedModel:
        model = TrainedModel(**kwargs)
        self.db.add(model)
        self.db.commit()
        self.db.refresh(model)
        return model


class DiagnosticFeedbackRepository:
    """Data access repository for clinician-verified diagnostic feedback."""

    def __init__(self, db: Session):
        self.db = db

    def create(self, **kwargs) -> DiagnosticFeedback:
        record = DiagnosticFeedback(**kwargs)
        self.db.add(record)
        self.db.commit()
        self.db.refresh(record)
        return record

    def list_unprocessed(self, target_disease: Optional[str] = None, limit: int = 100) -> List[DiagnosticFeedback]:
        stmt = select(DiagnosticFeedback).where(DiagnosticFeedback.is_used_for_retraining.is_(False))
        if target_disease:
            stmt = stmt.where(DiagnosticFeedback.target_disease == target_disease)
        stmt = stmt.order_by(DiagnosticFeedback.created_at.asc()).limit(limit)
        return list(self.db.scalars(stmt).all())

    def mark_as_retrained(self, feedback_ids: List[str]) -> None:
        if not feedback_ids:
            return
        stmt = (
            update(DiagnosticFeedback)
            .where(DiagnosticFeedback.id.in_(feedback_ids))
            .values(is_used_for_retraining=True)
        )
        self.db.execute(stmt)
        self.db.commit()


class DebateEventRepository:
    """Data access repository for durable DebateEventRecord persistence and ordered replay."""

    def __init__(self, db: Session):
        self.db = db

    def append_event(
        self,
        *,
        event_id: str,
        session_id: str,
        schema_version: str,
        event_type: str,
        status: str,
        payload: Dict[str, Any],
        evidence_references: List[str],
        event_metadata: Dict[str, Any],
        agent_role: Optional[str] = None,
        target_agent_role: Optional[str] = None,
        round_number: Optional[int] = None,
        claim_id: Optional[str] = None,
        created_at: Optional[Any] = None,
        max_retries: int = 5,
    ) -> DebateEventRecord:
        """Persist an event with a strictly monotonic per-session sequence number under concurrency."""
        for attempt in range(max_retries):
            max_seq = self.db.scalar(
                select(func.max(DebateEventRecord.sequence_number)).where(
                    DebateEventRecord.session_id == session_id
                )
            )
            next_seq = int(max_seq or 0) + 1
            record = DebateEventRecord(
                id=event_id,
                session_id=session_id,
                schema_version=schema_version,
                sequence_number=next_seq,
                event_type=event_type,
                agent_role=agent_role,
                target_agent_role=target_agent_role,
                round_number=round_number,
                claim_id=claim_id,
                status=status,
                evidence_references=evidence_references,
                payload=payload,
                event_metadata=event_metadata,
                **({"created_at": created_at} if created_at is not None else {}),
            )
            self.db.add(record)
            try:
                self.db.commit()
                self.db.refresh(record)
                return record
            except IntegrityError:
                self.db.rollback()
                if attempt == max_retries - 1:
                    raise
        raise RuntimeError("Failed to allocate unique monotonic sequence_number")

    def list_events_after(
        self,
        session_id: str,
        after_sequence: int = 0,
        limit: int = 500,
    ) -> List[DebateEventRecord]:
        stmt = (
            select(DebateEventRecord)
            .where(
                DebateEventRecord.session_id == session_id,
                DebateEventRecord.sequence_number > after_sequence,
            )
            .order_by(DebateEventRecord.sequence_number.asc())
            .limit(limit)
        )
        return list(self.db.scalars(stmt).all())

    def get_latest_sequence(self, session_id: str) -> int:
        val = self.db.scalar(
            select(func.max(DebateEventRecord.sequence_number)).where(
                DebateEventRecord.session_id == session_id
            )
        )
        return int(val or 0)


class TrajectoryForecastRepository:
    """Data access repository for Disease Trajectory Forecasts and subsequent outcome observations."""

    def __init__(self, db: Session):
        self.db = db

    def create(
        self,
        user_id: str,
        model_version: str,
        model_type: str,
        disease_domain: str,
        overall_direction: str,
        forecast_payload: Dict[str, Any],
        current_risk_percent: Optional[float] = None,
        epistemic_doubt_score: float = 0.0,
        input_evidence_refs: Optional[List[str]] = None,
        safety_warnings_preserved: Optional[List[Dict[str, Any]]] = None,
        analysis_session_id: Optional[str] = None,
        forecast_id: Optional[str] = None,
    ) -> DiseaseTrajectoryForecast:
        record = DiseaseTrajectoryForecast(
            id=forecast_id,
            user_id=user_id,
            analysis_session_id=analysis_session_id,
            model_version=model_version,
            model_type=model_type,
            disease_domain=disease_domain,
            overall_direction=overall_direction,
            current_risk_percent=current_risk_percent,
            epistemic_doubt_score=epistemic_doubt_score,
            forecast_payload=forecast_payload,
            input_evidence_refs=input_evidence_refs or [],
            safety_warnings_preserved=safety_warnings_preserved or [],
        )
        self.db.add(record)
        self.db.commit()
        self.db.refresh(record)
        return record

    def get_by_id(self, forecast_id: str, user_id: Optional[str] = None) -> Optional[DiseaseTrajectoryForecast]:
        stmt = select(DiseaseTrajectoryForecast).where(DiseaseTrajectoryForecast.id == forecast_id)
        if user_id:
            stmt = stmt.where(DiseaseTrajectoryForecast.user_id == user_id)
        return self.db.scalars(stmt).first()

    def list_by_user_id(self, user_id: str, limit: int = 20) -> List[DiseaseTrajectoryForecast]:
        stmt = (
            select(DiseaseTrajectoryForecast)
            .where(DiseaseTrajectoryForecast.user_id == user_id)
            .order_by(DiseaseTrajectoryForecast.created_at.desc())
            .limit(limit)
        )
        return list(self.db.scalars(stmt).all())

    def record_observation(
        self,
        forecast_id: str,
        user_id: str,
        actual_outcome_label: Optional[int] = None,
        observed_risk_percent: Optional[float] = None,
        observed_biomarkers: Optional[Dict[str, Any]] = None,
        notes: Optional[str] = None,
        observed_at: Optional[Any] = None,
    ) -> TrajectoryOutcomeObservation:
        kwargs: Dict[str, Any] = {
            "forecast_id": forecast_id,
            "user_id": user_id,
            "actual_outcome_label": actual_outcome_label,
            "observed_risk_percent": observed_risk_percent,
            "observed_biomarkers": observed_biomarkers or {},
            "notes": notes,
        }
        if observed_at is not None:
            kwargs["observed_at"] = observed_at
        obs = TrajectoryOutcomeObservation(**kwargs)
        self.db.add(obs)
        self.db.commit()
        self.db.refresh(obs)
        return obs


class CounterfactualScenarioRepository:
    """Data access repository for persisted CounterfactualScenarioRecord objects."""

    def __init__(self, db: Session):
        self.db = db

    def create(
        self,
        *,
        scenario_id: str,
        user_id: str,
        disease_domain: str,
        status: str,
        model_version: str,
        epistemic_doubt_score: float,
        interventions_input: List[Dict[str, Any]],
        scenario_payload: Dict[str, Any],
        baseline_forecast_id: Optional[str] = None,
        analysis_session_id: Optional[str] = None,
    ) -> CounterfactualScenarioRecord:
        rec = CounterfactualScenarioRecord(
            id=scenario_id,
            user_id=user_id,
            baseline_forecast_id=baseline_forecast_id,
            analysis_session_id=analysis_session_id,
            disease_domain=disease_domain,
            status=status,
            model_version=model_version,
            epistemic_doubt_score=epistemic_doubt_score,
            interventions_input=interventions_input,
            scenario_payload=scenario_payload,
        )
        self.db.add(rec)
        self.db.commit()
        self.db.refresh(rec)
        return rec

    def get_by_id(self, scenario_id: str) -> Optional[CounterfactualScenarioRecord]:
        return self.db.scalars(
            select(CounterfactualScenarioRecord).where(CounterfactualScenarioRecord.id == scenario_id)
        ).first()

    def list_by_user_id(self, user_id: str, limit: int = 20) -> List[CounterfactualScenarioRecord]:
        stmt = (
            select(CounterfactualScenarioRecord)
            .where(CounterfactualScenarioRecord.user_id == user_id)
            .order_by(CounterfactualScenarioRecord.created_at.desc())
            .limit(limit)
        )
        return list(self.db.scalars(stmt).all())

    def delete_by_id(self, scenario_id: str) -> bool:
        rec = self.get_by_id(scenario_id)
        if rec is None:
            return False
        self.db.delete(rec)
        self.db.commit()
        return True

