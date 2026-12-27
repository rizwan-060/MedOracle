"""Database repository implementations for MedOracle.

Encapsulates all database persistence operations using SQLAlchemy 2.0 select/insert/update
constructs, strictly preventing raw SQL string concatenation.
"""

from datetime import datetime
from typing import Any, Dict, List, Optional, Tuple
from sqlalchemy import String, cast, delete, func, or_, select, text, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.core.cache import CacheManager
from app.database.models import (
    AdminAuditLog,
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
    normalize_specialty_name,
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

    def create(
        self,
        email: str,
        hashed_password: str,
        full_name: str,
        *,
        role: str = "patient",
        is_admin: bool = False,
        is_verified: bool = False,
    ) -> User:
        user = User(
            email=email.lower(),
            hashed_password=hashed_password,
            full_name=full_name,
            role=role,
            is_admin=is_admin,
            is_verified=is_verified,
        )
        self.db.add(user)
        self.db.commit()
        self.db.refresh(user)
        return user

    def set_admin_role(
        self,
        user_id: str,
        *,
        hashed_password: Optional[str] = None,
        full_name: Optional[str] = None,
        is_admin: bool = True,
        role: str = "admin",
        is_verified: bool = True,
        is_active: bool = True,
    ) -> Optional[User]:
        """CLI-only helper to promote or update an admin account and invalidate identity cache."""
        stmt = select(User).where(User.id == user_id)
        user = self.db.scalars(stmt).first()
        if user is None:
            return None
        user.is_admin = is_admin
        user.role = role
        user.is_verified = is_verified
        user.is_active = is_active
        if hashed_password is not None:
            user.hashed_password = hashed_password
        if full_name is not None:
            user.full_name = full_name
        self.db.commit()
        self.db.refresh(user)
        self.cache.delete(self.cache.build_key("db", "user", user_id))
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
                if hasattr(profile, key):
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

    @staticmethod
    def normalize_specialty(specialty: str) -> str:
        """Return a canonical lowercase underscore-delimited specialty key."""
        return normalize_specialty_name(specialty)

    def get_by_id(self, doctor_id: str) -> Optional[Doctor]:
        """Fetch any doctor record by primary ID (admin/seeding lookup)."""
        stmt = select(Doctor).where(Doctor.id == doctor_id)
        return self.db.scalars(stmt).first()

    def get_verified_by_id(self, doctor_id: str) -> Optional[Doctor]:
        """Fetch a doctor by ID only if active, verified, and non-synthetic."""
        stmt = select(Doctor).where(
            Doctor.id == doctor_id,
            Doctor.is_active.is_(True),
            Doctor.is_verified.is_(True),
            Doctor.is_synthetic.is_(False),
        )
        return self.db.scalars(stmt).first()

    def _apply_directory_filters(
        self,
        stmt: Any,
        *,
        specialty: Optional[str] = None,
        city: Optional[str] = None,
        area: Optional[str] = None,
        is_active: Optional[bool] = True,
        is_verified: Optional[bool] = None,
        include_synthetic: bool = True,
        is_available: Optional[bool] = None,
    ) -> Any:
        if specialty and specialty.strip():
            norm = self.normalize_specialty(specialty)
            raw = specialty.strip()
            stmt = stmt.where(
                or_(
                    Doctor.specialty_normalized == norm,
                    Doctor.specialty.ilike(f"%{raw}%"),
                )
            )
        if city and city.strip():
            stmt = stmt.where(Doctor.city.ilike(f"%{city.strip()}%"))
        if area and area.strip():
            stmt = stmt.where(Doctor.area.ilike(f"%{area.strip()}%"))
        if is_active is not None:
            stmt = stmt.where(Doctor.is_active.is_(is_active))
        if is_verified is not None:
            stmt = stmt.where(Doctor.is_verified.is_(is_verified))
        if not include_synthetic:
            stmt = stmt.where(Doctor.is_synthetic.is_(False))
        if is_available is not None:
            stmt = stmt.where(Doctor.is_available.is_(is_available))
        return stmt

    def list_doctors(
        self,
        *,
        specialty: Optional[str] = None,
        city: Optional[str] = None,
        area: Optional[str] = None,
        is_active: Optional[bool] = True,
        is_verified: Optional[bool] = True,
        include_synthetic: bool = False,
        is_available: Optional[bool] = None,
        offset: int = 0,
        limit: int = 50,
    ) -> List[Doctor]:
        """List directory entries with safe production defaults and optional pagination.

        Defaults enforce active, verified, non-synthetic records. Development/testing callers
        must explicitly pass ``include_synthetic=True`` and/or ``is_verified=None``.
        Note: ``is_available`` is a static referral-acceptance flag, not live slot booking.
        """
        stmt = self._apply_directory_filters(
            select(Doctor),
            specialty=specialty,
            city=city,
            area=area,
            is_active=is_active,
            is_verified=is_verified,
            include_synthetic=include_synthetic,
            is_available=is_available,
        )
        safe_offset = max(0, offset)
        safe_limit = max(1, min(limit, 500))
        stmt = (
            stmt.order_by(Doctor.rating.desc(), Doctor.name.asc())
            .offset(safe_offset)
            .limit(safe_limit)
        )
        return list(self.db.scalars(stmt).all())

    def list_verified_active_doctors(
        self,
        *,
        specialty: Optional[str] = None,
        city: Optional[str] = None,
        area: Optional[str] = None,
        is_available: Optional[bool] = True,
        offset: int = 0,
        limit: int = 50,
    ) -> List[Doctor]:
        """Production-safe referral query enforcing active, verified, non-synthetic doctors.

        Never falls back to synthetic or unverified records when no verified doctors match.
        """
        return self.list_doctors(
            specialty=specialty,
            city=city,
            area=area,
            is_active=True,
            is_verified=True,
            include_synthetic=False,
            is_available=is_available,
            offset=offset,
            limit=limit,
        )

    def count_doctors(
        self,
        *,
        specialty: Optional[str] = None,
        city: Optional[str] = None,
        area: Optional[str] = None,
        is_active: Optional[bool] = True,
        is_verified: Optional[bool] = True,
        include_synthetic: bool = False,
        is_available: Optional[bool] = None,
    ) -> int:
        """Count directory entries matching the given filters (production-safe defaults)."""
        stmt = self._apply_directory_filters(
            select(func.count(Doctor.id)),
            specialty=specialty,
            city=city,
            area=area,
            is_active=is_active,
            is_verified=is_verified,
            include_synthetic=include_synthetic,
            is_available=is_available,
        )
        return int(self.db.scalar(stmt) or 0)

    def search_by_specialty(
        self, specialty: str, city: Optional[str] = None, limit: int = 10
    ) -> List[Doctor]:
        """Legacy specialty lookup (excludes synthetic records; prefer list_verified_active_doctors)."""
        return self.list_doctors(
            specialty=specialty,
            city=city,
            is_active=True,
            is_verified=None,
            include_synthetic=False,
            is_available=True,
            limit=limit,
        )

    def create(self, **kwargs) -> Doctor:
        kwargs.pop("specialty_normalized", None)
        doctor_id = kwargs.get("id")
        if doctor_id and self.get_by_id(doctor_id) is not None:
            raise ValueError(f"Doctor with id '{doctor_id}' already exists")
        doctor = Doctor(**kwargs)
        self.db.add(doctor)
        try:
            self.db.commit()
        except IntegrityError as exc:
            self.db.rollback()
            raise ValueError(f"Failed to create doctor: {exc}") from exc
        self.db.refresh(doctor)
        return doctor

    def update(self, doctor_id: str, **kwargs) -> Optional[Doctor]:
        """Update mutable fields on an existing doctor record."""
        doctor = self.get_by_id(doctor_id)
        if doctor is None:
            return None
        for key, value in kwargs.items():
            if hasattr(doctor, key) and key not in {"id", "created_at", "specialty_normalized"}:
                setattr(doctor, key, value)
        try:
            self.db.commit()
        except IntegrityError as exc:
            self.db.rollback()
            raise ValueError(f"Failed to update doctor '{doctor_id}': {exc}") from exc
        self.db.refresh(doctor)
        return doctor

    def upsert_batch(self, records: List[Dict[str, Any]]) -> Dict[str, Any]:
        """Idempotently insert or update doctor records in a single batch transaction."""
        from app.schemas.doctor import DoctorCreate

        summary: Dict[str, Any] = {
            "inserted": 0,
            "updated": 0,
            "skipped": 0,
            "failed": 0,
            "errors": [],
        }
        valid_payloads: List[Dict[str, Any]] = []
        seen_ids: set[str] = set()

        for idx, raw in enumerate(records):
            if not isinstance(raw, dict):
                summary["failed"] += 1
                summary["errors"].append(
                    {"index": idx, "id": None, "error": "Record must be a JSON object"}
                )
                continue
            try:
                validated = DoctorCreate(**raw)
            except Exception as exc:
                summary["failed"] += 1
                summary["errors"].append(
                    {"index": idx, "id": raw.get("id"), "error": str(exc)}
                )
                continue

            data = validated.model_dump()
            doc_id = data.get("id")
            if doc_id:
                if doc_id in seen_ids:
                    summary["skipped"] += 1
                    continue
                seen_ids.add(doc_id)
            valid_payloads.append(data)

        if not valid_payloads:
            return summary

        ids_to_lookup = [p["id"] for p in valid_payloads if p.get("id")]
        existing_map: Dict[str, Doctor] = {}
        if ids_to_lookup:
            existing_rows = self.db.scalars(
                select(Doctor).where(Doctor.id.in_(ids_to_lookup))
            ).all()
            existing_map = {row.id: row for row in existing_rows}

        for data in valid_payloads:
            doc_id = data.get("id")
            if doc_id and doc_id in existing_map:
                existing = existing_map[doc_id]
                changed = False
                for key, value in data.items():
                    if key == "id":
                        continue
                    current = getattr(existing, key)
                    if current != value:
                        setattr(existing, key, value)
                        changed = True
                if changed:
                    summary["updated"] += 1
                else:
                    summary["skipped"] += 1
            else:
                if not doc_id:
                    data.pop("id", None)
                self.db.add(Doctor(**data))
                summary["inserted"] += 1

        try:
            self.db.commit()
        except Exception as exc:
            self.db.rollback()
            raise RuntimeError(f"Batch doctor upsert failed: {exc}") from exc

        return summary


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


class AdminAuditLogRepository:
    """Append-only repository for immutable AdminAuditLog records (Step 16.1)."""

    def __init__(self, db: Session):
        self.db = db

    def create(
        self,
        *,
        admin_user_id: str,
        action: str,
        target_type: str,
        target_id: Optional[str] = None,
        details: Optional[Dict[str, Any]] = None,
        outcome: str = "success",
    ) -> AdminAuditLog:
        entry = AdminAuditLog(
            admin_user_id=admin_user_id,
            action=action,
            target_type=target_type,
            target_id=target_id,
            details=details or {},
            outcome=outcome,
        )
        self.db.add(entry)
        self.db.commit()
        self.db.refresh(entry)
        return entry

    def _apply_filters(
        self,
        stmt: Any,
        *,
        action: Optional[str] = None,
        admin_user_id: Optional[str] = None,
        target_type: Optional[str] = None,
        from_date: Optional[datetime] = None,
        to_date: Optional[datetime] = None,
    ) -> Any:
        if action and action.strip():
            stmt = stmt.where(AdminAuditLog.action == action.strip())
        if admin_user_id and admin_user_id.strip():
            stmt = stmt.where(AdminAuditLog.admin_user_id == admin_user_id.strip())
        if target_type and target_type.strip():
            stmt = stmt.where(AdminAuditLog.target_type == target_type.strip())
        if from_date is not None:
            stmt = stmt.where(AdminAuditLog.created_at >= from_date)
        if to_date is not None:
            stmt = stmt.where(AdminAuditLog.created_at <= to_date)
        return stmt

    def list_logs(
        self,
        *,
        action: Optional[str] = None,
        admin_user_id: Optional[str] = None,
        target_type: Optional[str] = None,
        from_date: Optional[datetime] = None,
        to_date: Optional[datetime] = None,
        limit: int = 50,
        offset: int = 0,
    ) -> Tuple[List[AdminAuditLog], int]:
        safe_limit = max(1, min(limit, 500))
        safe_offset = max(0, offset)

        count_stmt = self._apply_filters(
            select(func.count(AdminAuditLog.id)),
            action=action,
            admin_user_id=admin_user_id,
            target_type=target_type,
            from_date=from_date,
            to_date=to_date,
        )
        total = int(self.db.scalar(count_stmt) or 0)

        data_stmt = (
            self._apply_filters(
                select(AdminAuditLog),
                action=action,
                admin_user_id=admin_user_id,
                target_type=target_type,
                from_date=from_date,
                to_date=to_date,
            )
            .order_by(AdminAuditLog.created_at.desc(), AdminAuditLog.id.desc())
            .offset(safe_offset)
            .limit(safe_limit)
        )
        items = list(self.db.scalars(data_stmt).all())
        return items, total

    def list_recent(self, limit: int = 10) -> List[AdminAuditLog]:
        items, _ = self.list_logs(limit=limit, offset=0)
        return items


class AdminOverviewRepository:
    """Read-only database queries for the admin operational overview (Step 16.1)."""

    def __init__(self, db: Session):
        self.db = db

    def ping_db(self) -> bool:
        try:
            self.db.execute(text("SELECT 1"))
            return True
        except Exception:
            return False

    def get_session_counts(self, stuck_cutoff: datetime) -> Dict[str, int]:
        active = int(
            self.db.scalar(
                select(func.count(AnalysisSession.id)).where(
                    AnalysisSession.status.in_(["pending", "running"])
                )
            )
            or 0
        )
        stuck = int(
            self.db.scalar(
                select(func.count(AnalysisSession.id)).where(
                    AnalysisSession.status == "running",
                    AnalysisSession.updated_at < stuck_cutoff,
                )
            )
            or 0
        )
        flagged = int(
            self.db.scalar(
                select(func.count(AnalysisSession.id)).where(
                    or_(
                        AnalysisSession.has_minority_dissent.is_(True),
                        AnalysisSession.status == "failed",
                    )
                )
            )
            or 0
        )
        return {
            "active_sessions": active,
            "stuck_sessions": stuck,
            "flagged_sessions": flagged,
        }


class AdminSystemRepository:
    """Database health, integrity checks, and safe session remediation (Step 16.2)."""

    def __init__(self, db: Session):
        self.db = db

    def ping_db(self) -> bool:
        try:
            self.db.execute(text("SELECT 1"))
            return True
        except Exception:
            return False

    def get_alembic_current_revision(self) -> Optional[str]:
        try:
            from alembic.migration import MigrationContext

            conn = self.db.connection()
            context = MigrationContext.configure(conn)
            return context.get_current_revision()
        except Exception:
            return None

    def count_stuck_sessions(self, stuck_cutoff: datetime) -> int:
        return int(
            self.db.scalar(
                select(func.count(AnalysisSession.id)).where(
                    AnalysisSession.status == "running",
                    AnalysisSession.updated_at < stuck_cutoff,
                )
            )
            or 0
        )

    def get_integrity_summary(self) -> Dict[str, int]:
        sessions_missing_user = int(
            self.db.scalar(
                select(func.count(AnalysisSession.id)).where(
                    ~AnalysisSession.user_id.in_(select(User.id))
                )
            )
            or 0
        )
        agent_outputs_missing_session = int(
            self.db.scalar(
                select(func.count(AgentOutput.id)).where(
                    ~AgentOutput.analysis_session_id.in_(select(AnalysisSession.id))
                )
            )
            or 0
        )
        risk_results_unlinked_session = int(
            self.db.scalar(
                select(func.count(RiskResult.id)).where(
                    RiskResult.analysis_session_id.is_not(None),
                    ~RiskResult.analysis_session_id.in_(select(AnalysisSession.id)),
                )
            )
            or 0
        )
        completed_sessions_missing_verdict = int(
            self.db.scalar(
                select(func.count(AnalysisSession.id)).where(
                    AnalysisSession.status == "completed",
                    or_(
                        AnalysisSession.consensus_verdict.is_(None),
                        cast(AnalysisSession.consensus_verdict, String) == "null",
                    ),
                )
            )
            or 0
        )
        sessions_with_stale_graph_hash = int(
            self.db.scalar(
                select(func.count(AnalysisSession.id)).where(
                    AnalysisSession.status != "completed",
                    AnalysisSession.reasoning_graph_source_hash.is_not(None),
                )
            )
            or 0
        )
        doctors_invalid_coordinates = int(
            self.db.scalar(
                select(func.count(Doctor.id)).where(
                    or_(
                        (Doctor.latitude.is_not(None) & ((Doctor.latitude < -90.0) | (Doctor.latitude > 90.0))),
                        (Doctor.longitude.is_not(None) & ((Doctor.longitude < -180.0) | (Doctor.longitude > 180.0))),
                        (Doctor.latitude.is_(None) & Doctor.longitude.is_not(None)),
                        (Doctor.latitude.is_not(None) & Doctor.longitude.is_(None)),
                    )
                )
            )
            or 0
        )
        total_anomalies = (
            sessions_missing_user
            + agent_outputs_missing_session
            + risk_results_unlinked_session
            + completed_sessions_missing_verdict
            + sessions_with_stale_graph_hash
            + doctors_invalid_coordinates
        )
        return {
            "sessions_missing_user": sessions_missing_user,
            "agent_outputs_missing_session": agent_outputs_missing_session,
            "risk_results_unlinked_session": risk_results_unlinked_session,
            "completed_sessions_missing_verdict": completed_sessions_missing_verdict,
            "sessions_with_stale_graph_hash": sessions_with_stale_graph_hash,
            "doctors_invalid_coordinates": doctors_invalid_coordinates,
            "total_anomalies": total_anomalies,
        }

    def list_stuck_sessions(self, stuck_cutoff: datetime) -> List[AnalysisSession]:
        stmt = (
            select(AnalysisSession)
            .where(
                AnalysisSession.status == "running",
                AnalysisSession.updated_at < stuck_cutoff,
            )
            .order_by(AnalysisSession.updated_at.asc(), AnalysisSession.id.asc())
        )
        return list(self.db.scalars(stmt).all())

    def count_stale_graph_hashes(self) -> int:
        return int(
            self.db.scalar(
                select(func.count(AnalysisSession.id)).where(
                    AnalysisSession.status != "completed",
                    AnalysisSession.reasoning_graph_source_hash.is_not(None),
                )
            )
            or 0
        )

    def repair_stuck_sessions(
        self,
        *,
        stuck_cutoff: datetime,
        timeout_minutes: int,
        invalidate_stale_hashes: bool = True,
        now: datetime,
    ) -> Tuple[List[str], int]:
        stuck_sessions = self.list_stuck_sessions(stuck_cutoff)
        repaired_ids: List[str] = []
        stale_invalidated = 0
        timeout_msg = (
            f"Session timed out after {timeout_minutes} minute(s) and was marked failed by admin remediation."
        )

        for session in stuck_sessions:
            session.status = "failed"
            session.current_phase = "failed"
            session.error_message = timeout_msg
            session.updated_at = now
            if invalidate_stale_hashes and session.reasoning_graph_source_hash is not None:
                session.reasoning_graph_source_hash = None
                session.reasoning_graph_updated_at = None
                stale_invalidated += 1
            repaired_ids.append(session.id)

        if invalidate_stale_hashes:
            stale_stmt = select(AnalysisSession).where(
                AnalysisSession.status != "completed",
                AnalysisSession.reasoning_graph_source_hash.is_not(None),
            )
            for session in self.db.scalars(stale_stmt).all():
                if session.id not in repaired_ids:
                    session.reasoning_graph_source_hash = None
                    session.reasoning_graph_updated_at = None
                    stale_invalidated += 1

        self.db.commit()
        return repaired_ids, stale_invalidated


class AdminDirectoryRepository:
    """Admin user and doctor directory persistence operations (Step 16.3)."""

    def __init__(self, db: Session, cache: Optional[CacheManager] = None):
        self.db = db
        self.cache = cache or CacheManager.get_instance()

    def list_users(
        self,
        *,
        q: Optional[str] = None,
        is_active: Optional[bool] = None,
        is_verified: Optional[bool] = None,
        limit: int = 50,
        offset: int = 0,
    ) -> Tuple[List[Tuple[User, int]], int]:
        safe_limit = max(1, min(limit, 500))
        safe_offset = max(0, offset)

        filters = []
        if q and q.strip():
            pattern = f"%{q.strip()}%"
            filters.append(or_(User.email.ilike(pattern), User.full_name.ilike(pattern)))
        if is_active is not None:
            filters.append(User.is_active.is_(is_active))
        if is_verified is not None:
            filters.append(User.is_verified.is_(is_verified))

        count_stmt = select(func.count(User.id))
        if filters:
            count_stmt = count_stmt.where(*filters)
        total = int(self.db.scalar(count_stmt) or 0)

        data_stmt = (
            select(User, func.count(AnalysisSession.id).label("assessment_count"))
            .outerjoin(AnalysisSession, AnalysisSession.user_id == User.id)
        )
        if filters:
            data_stmt = data_stmt.where(*filters)
        data_stmt = (
            data_stmt.group_by(User.id)
            .order_by(User.created_at.desc(), User.id.desc())
            .offset(safe_offset)
            .limit(safe_limit)
        )
        rows = [(user, int(count or 0)) for user, count in self.db.execute(data_stmt).all()]
        return rows, total

    def get_user_with_assessment_count(self, user_id: str) -> Optional[Tuple[User, int]]:
        stmt = (
            select(User, func.count(AnalysisSession.id).label("assessment_count"))
            .outerjoin(AnalysisSession, AnalysisSession.user_id == User.id)
            .where(User.id == user_id)
            .group_by(User.id)
        )
        row = self.db.execute(stmt).first()
        if row is None:
            return None
        return row[0], int(row[1] or 0)

    def update_user_flags(
        self,
        user_id: str,
        *,
        is_active: Optional[bool] = None,
        is_verified: Optional[bool] = None,
    ) -> Optional[Tuple[User, int]]:
        user = self.db.scalars(select(User).where(User.id == user_id)).first()
        if user is None:
            return None
        if is_active is not None:
            user.is_active = is_active
        if is_verified is not None:
            user.is_verified = is_verified
        self.db.commit()
        self.db.refresh(user)
        # Immediately invalidate cached JWT identity so deactivation takes effect right away
        self.cache.delete(self.cache.build_key("db", "user", user_id))
        return self.get_user_with_assessment_count(user_id)

    def list_doctors(
        self,
        *,
        is_verified: Optional[bool] = None,
        is_synthetic: Optional[bool] = None,
        is_active: Optional[bool] = None,
        specialty: Optional[str] = None,
        city: Optional[str] = None,
        limit: int = 50,
        offset: int = 0,
    ) -> Tuple[List[Doctor], int]:
        safe_limit = max(1, min(limit, 500))
        safe_offset = max(0, offset)

        filters = []
        if is_verified is not None:
            filters.append(Doctor.is_verified.is_(is_verified))
        if is_synthetic is not None:
            filters.append(Doctor.is_synthetic.is_(is_synthetic))
        if is_active is not None:
            filters.append(Doctor.is_active.is_(is_active))
        if specialty and specialty.strip():
            norm = normalize_specialty_name(specialty)
            filters.append(
                or_(
                    Doctor.specialty_normalized == norm,
                    Doctor.specialty.ilike(f"%{specialty.strip()}%"),
                )
            )
        if city and city.strip():
            filters.append(Doctor.city.ilike(f"%{city.strip()}%"))

        count_stmt = select(func.count(Doctor.id))
        if filters:
            count_stmt = count_stmt.where(*filters)
        total = int(self.db.scalar(count_stmt) or 0)

        data_stmt = select(Doctor)
        if filters:
            data_stmt = data_stmt.where(*filters)
        data_stmt = (
            data_stmt.order_by(Doctor.updated_at.desc(), Doctor.name.asc())
            .offset(safe_offset)
            .limit(safe_limit)
        )
        items = list(self.db.scalars(data_stmt).all())
        return items, total

    def purge_synthetic_doctors(self) -> int:
        res = self.db.execute(delete(Doctor).where(Doctor.is_synthetic.is_(True)))
        self.db.commit()
        return int(res.rowcount or 0)


class AdminClinicalAuditRepository:
    """Read-only queries for pseudonymous debate audit and forecasting oversight (Step 16.4)."""

    def __init__(self, db: Session):
        self.db = db

    def list_sessions_for_flag_review(
        self,
        *,
        status: Optional[str] = None,
        urgency_level: Optional[str] = None,
        limit: int = 500,
    ) -> List[AnalysisSession]:
        safe_limit = max(1, min(limit, 1000))
        stmt = select(AnalysisSession)
        if status and status.strip():
            stmt = stmt.where(AnalysisSession.status == status.strip())
        if urgency_level and urgency_level.strip():
            stmt = stmt.where(AnalysisSession.urgency_level == urgency_level.strip())
        stmt = stmt.order_by(AnalysisSession.updated_at.desc(), AnalysisSession.created_at.desc()).limit(safe_limit)
        return list(self.db.scalars(stmt).all())

    def get_session_audit_bundle(
        self, session_id: str
    ) -> Optional[Tuple[AnalysisSession, List[AgentOutput], List[DebateEventRecord]]]:
        session = self.db.scalars(
            select(AnalysisSession).where(AnalysisSession.id == session_id)
        ).first()
        if session is None:
            return None

        agent_outputs = list(
            self.db.scalars(
                select(AgentOutput)
                .where(AgentOutput.analysis_session_id == session_id)
                .order_by(AgentOutput.round_number.asc(), AgentOutput.created_at.asc())
            ).all()
        )
        debate_events = list(
            self.db.scalars(
                select(DebateEventRecord)
                .where(DebateEventRecord.session_id == session_id)
                .order_by(DebateEventRecord.sequence_number.asc())
            ).all()
        )
        return session, agent_outputs, debate_events

    def list_forecasts_with_observations(self) -> List[DiseaseTrajectoryForecast]:
        stmt = (
            select(DiseaseTrajectoryForecast)
            .options(selectinload(DiseaseTrajectoryForecast.observations))
            .order_by(DiseaseTrajectoryForecast.created_at.desc())
        )
        return list(self.db.scalars(stmt).all())

    def list_counterfactual_scenarios(self, limit: int = 1000) -> List[CounterfactualScenarioRecord]:
        safe_limit = max(1, min(limit, 2000))
        stmt = (
            select(CounterfactualScenarioRecord)
            .order_by(CounterfactualScenarioRecord.created_at.desc())
            .limit(safe_limit)
        )
        return list(self.db.scalars(stmt).all())


class AdminMlRepository:
    """Admin persistence queries for ML model registry and diagnostic feedback queue (Step 16.5)."""

    def __init__(self, db: Session):
        self.db = db

    def list_models(self, limit: int = 100) -> List[TrainedModel]:
        safe_limit = max(1, min(limit, 500))
        stmt = (
            select(TrainedModel)
            .order_by(TrainedModel.is_active.desc(), TrainedModel.created_at.desc())
            .limit(safe_limit)
        )
        return list(self.db.scalars(stmt).all())

    def get_model_by_id(self, model_id: str) -> Optional[TrainedModel]:
        return self.db.scalars(select(TrainedModel).where(TrainedModel.id == model_id)).first()

    def activate_model(self, model_id: str) -> Optional[TrainedModel]:
        target = self.get_model_by_id(model_id)
        if target is None:
            return None

        self.db.execute(
            update(TrainedModel)
            .where(TrainedModel.target_disease == target.target_disease)
            .values(is_active=False)
        )
        target.is_active = True
        self.db.commit()
        self.db.refresh(target)
        return target

    def list_feedbacks(
        self,
        *,
        unprocessed_only: bool = False,
        target_disease: Optional[str] = None,
        limit: int = 50,
        offset: int = 0,
    ) -> Tuple[List[DiagnosticFeedback], int, int]:
        safe_limit = max(1, min(limit, 500))
        safe_offset = max(0, offset)

        filters = []
        if unprocessed_only:
            filters.append(DiagnosticFeedback.is_used_for_retraining.is_(False))
        if target_disease and target_disease.strip():
            filters.append(DiagnosticFeedback.target_disease == target_disease.strip())

        count_stmt = select(func.count(DiagnosticFeedback.id))
        if filters:
            count_stmt = count_stmt.where(*filters)
        total = int(self.db.scalar(count_stmt) or 0)

        pending_count = int(
            self.db.scalar(
                select(func.count(DiagnosticFeedback.id)).where(
                    DiagnosticFeedback.is_used_for_retraining.is_(False)
                )
            )
            or 0
        )

        data_stmt = select(DiagnosticFeedback)
        if filters:
            data_stmt = data_stmt.where(*filters)
        data_stmt = (
            data_stmt.order_by(DiagnosticFeedback.created_at.desc())
            .offset(safe_offset)
            .limit(safe_limit)
        )
        items = list(self.db.scalars(data_stmt).all())
        return items, total, pending_count


class AdminWorkerRepository:
    """Read-only queries for worker status and job DAG telemetry (Step 16.6)."""

    def __init__(self, db: Session):
        self.db = db

    def list_active_sessions(self, limit: int = 100) -> List[AnalysisSession]:
        safe_limit = max(1, min(limit, 500))
        stmt = (
            select(AnalysisSession)
            .where(AnalysisSession.status.in_(["pending", "running", "retrying"]))
            .order_by(AnalysisSession.updated_at.desc())
            .limit(safe_limit)
        )
        return list(self.db.scalars(stmt).all())

    def get_job_bundle(
        self, job_id: str
    ) -> Optional[Tuple[AnalysisSession, List[AgentOutput], List[DebateEventRecord]]]:
        return AdminClinicalAuditRepository(self.db).get_session_audit_bundle(job_id)

