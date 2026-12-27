"""Admin ML registry, NLP dynamic ontology, and LLM telemetry services (Step 16.5)."""

from __future__ import annotations

from typing import Dict, List, Literal, Optional

from sqlalchemy.orm import Session

from app.database.repositories import AdminMlRepository
from app.ml.feedback.retrainer import ContinuousRetrainer
from app.ml.inference.ontology_manager import DynamicOntologyManager, UnmappedPhraseBuffer
from app.ml.inference.predictor import RealtimePredictor
from app.schemas.admin import (
    AdminDiagnosticFeedbackItem,
    AdminLlmProviderTelemetry,
    AdminLlmTelemetryResponse,
    AdminMlModelsResponse,
    AdminMlRetrainResponse,
    AdminMlRetrainTargetResult,
    AdminModelActivateResponse,
    AdminNlpSuggestedMatch,
    AdminNlpSynonymReviewResponse,
    AdminNlpUnmappedPhraseItem,
    AdminNlpUnmappedPhrasesResponse,
    AdminTrainedModelItem,
)
from app.services.admin.audit_service import record_admin_action
from app.services.admin.clinical_audit_service import mask_patient_id
from app.services.llm_service import LLMService, get_llm_service, get_llm_telemetry_tracker


def get_ml_models_and_feedback(
    db: Session,
    *,
    unprocessed_only: bool = False,
    target_disease: Optional[str] = None,
    feedback_limit: int = 50,
    feedback_offset: int = 0,
) -> AdminMlModelsResponse:
    """List registered ML models and pseudonymous clinician diagnostic feedback queue."""
    repo = AdminMlRepository(db)
    models = repo.list_models()
    feedbacks, total, pending_count = repo.list_feedbacks(
        unprocessed_only=unprocessed_only,
        target_disease=target_disease,
        limit=feedback_limit,
        offset=feedback_offset,
    )

    model_items = [
        AdminTrainedModelItem(
            id=m.id,
            name=m.name,
            version=m.version,
            target_disease=m.target_disease,
            algorithm=m.algorithm,
            dataset_source=m.dataset_source,
            artifact_path=m.artifact_path,
            metrics=dict(m.metrics or {}),
            feature_names=list(m.feature_names or []),
            is_active=bool(m.is_active),
            created_at=m.created_at,
            updated_at=m.updated_at,
        )
        for m in models
    ]

    feedback_items = [
        AdminDiagnosticFeedbackItem(
            id=fb.id,
            patient_ref=mask_patient_id(fb.user_id),
            analysis_session_id=fb.analysis_session_id,
            target_disease=fb.target_disease,
            predicted_label=fb.predicted_label,
            ground_truth_label=fb.ground_truth_label,
            confidence_at_prediction=fb.confidence_at_prediction,
            clinician_notes=fb.clinician_notes,
            is_used_for_retraining=bool(fb.is_used_for_retraining),
            created_at=fb.created_at,
        )
        for fb in feedbacks
    ]

    return AdminMlModelsResponse(
        models=model_items,
        feedback_queue=feedback_items,
        feedback_total=total,
        pending_feedback_count=pending_count,
    )


def activate_ml_model(
    db: Session,
    *,
    admin_user_id: str,
    model_id: str,
) -> AdminModelActivateResponse:
    """Activate a trained model version for its target disease and write an AdminAuditLog."""
    repo = AdminMlRepository(db)
    activated = repo.activate_model(model_id)
    if activated is None:
        raise LookupError(f"TrainedModel '{model_id}' not found.")

    audit_entry = record_admin_action(
        db,
        admin_user_id=admin_user_id,
        action="ml.model_activate",
        target_type="trained_model",
        target_id=activated.id,
        details={
            "name": activated.name,
            "version": activated.version,
            "target_disease": activated.target_disease,
            "algorithm": activated.algorithm,
        },
        outcome="success",
    )

    return AdminModelActivateResponse(
        model=AdminTrainedModelItem(
            id=activated.id,
            name=activated.name,
            version=activated.version,
            target_disease=activated.target_disease,
            algorithm=activated.algorithm,
            dataset_source=activated.dataset_source,
            artifact_path=activated.artifact_path,
            metrics=dict(activated.metrics or {}),
            feature_names=list(activated.feature_names or []),
            is_active=bool(activated.is_active),
            created_at=activated.created_at,
            updated_at=activated.updated_at,
        ),
        audit_log_id=audit_entry.id,
    )


def _normalize_retrain_targets(target_disease: str) -> List[str]:
    cleaned = target_disease.strip().lower()
    if cleaned == "all":
        return ["cardio", "diabetes", "symptoms"]
    if cleaned in ("cardiovascular", "cardio"):
        return ["cardio"]
    if cleaned in ("diabetes", "symptoms"):
        return [cleaned]
    raise ValueError(f"Unsupported retrain target '{target_disease}'.")


def trigger_ml_retrain(
    db: Session,
    *,
    admin_user_id: str,
    target_disease: str = "all",
    min_samples: int = 1,
    dry_run: bool = False,
    retrainer: Optional[ContinuousRetrainer] = None,
) -> AdminMlRetrainResponse:
    """Trigger gated ML active-learning retraining and persist an AdminAuditLog."""
    targets = _normalize_retrain_targets(target_disease)
    runner = retrainer or ContinuousRetrainer()
    results: List[AdminMlRetrainTargetResult] = []

    for domain in targets:
        if dry_run:
            buffered = runner.buffer.load_records(domain)
            results.append(
                AdminMlRetrainTargetResult(
                    target_disease=domain,
                    status="dry_run",
                    promoted=False,
                    samples_used=len(buffered),
                    message=(
                        f"Dry-run: {len(buffered)} buffered sample(s) found for '{domain}' "
                        f"(min_samples={min_samples})."
                    ),
                )
            )
            continue

        try:
            outcome = runner.retrain_model(
                target_disease=domain,
                min_samples=min_samples,
                db_session=db,
            )
            results.append(
                AdminMlRetrainTargetResult(
                    target_disease=outcome.target_disease,
                    status="promoted" if outcome.promoted else ("completed" if outcome.success else "skipped"),
                    promoted=bool(outcome.promoted),
                    samples_used=int(outcome.samples_used),
                    new_version=outcome.new_version,
                    message=outcome.message,
                )
            )
        except FileNotFoundError as exc:
            results.append(
                AdminMlRetrainTargetResult(
                    target_disease=domain,
                    status="skipped_missing_artifacts",
                    promoted=False,
                    samples_used=0,
                    message=f"Retraining skipped: {exc}",
                )
            )
        except Exception as exc:
            results.append(
                AdminMlRetrainTargetResult(
                    target_disease=domain,
                    status="failed",
                    promoted=False,
                    samples_used=0,
                    message=f"Retraining error: {exc}",
                )
            )

    audit_entry = record_admin_action(
        db,
        admin_user_id=admin_user_id,
        action="ml.retrain",
        target_type="ml_pipeline",
        target_id=target_disease,
        details={
            "dry_run": dry_run,
            "min_samples": min_samples,
            "results": [r.model_dump() for r in results],
        },
        outcome="success",
    )

    return AdminMlRetrainResponse(
        dry_run=dry_run,
        results=results,
        audit_log_id=audit_entry.id,
    )


def list_unmapped_nlp_phrases(
    *,
    limit: int = 50,
    ontology_manager: Optional[DynamicOntologyManager] = None,
    unmapped_buffer: Optional[UnmappedPhraseBuffer] = None,
) -> AdminNlpUnmappedPhrasesResponse:
    """List candidate unmapped clinical phrases without requiring full classifier warm-up."""
    ont = ontology_manager or DynamicOntologyManager.get_instance()
    buf = unmapped_buffer or UnmappedPhraseBuffer.get_instance(ontology_manager=ont)
    raw_items = buf.list_unmapped_phrases(limit=limit)

    items = [
        AdminNlpUnmappedPhraseItem(
            phrase=item["phrase"],
            occurrence_count=int(item.get("occurrence_count", 1)),
            first_seen=str(item.get("first_seen", "")),
            last_seen=str(item.get("last_seen", "")),
            suggested_matches=[
                AdminNlpSuggestedMatch(
                    canonical_symptom=s["canonical_symptom"],
                    similarity_score=float(s["similarity_score"]),
                    reference_phrase=s["reference_phrase"],
                )
                for s in item.get("suggested_matches", [])
            ],
        )
        for item in raw_items
    ]
    return AdminNlpUnmappedPhrasesResponse(
        total_unmapped=len(items),
        unmapped_phrases=items,
        total_dynamic_synonyms=len(ont.get_synonyms()),
    )


def review_nlp_synonym(
    db: Session,
    *,
    admin_user_id: str,
    phrase: str,
    action: Literal["approve", "reject"],
    canonical_symptom: Optional[str] = None,
    clinical_notes: Optional[str] = None,
    ontology_manager: Optional[DynamicOntologyManager] = None,
    unmapped_buffer: Optional[UnmappedPhraseBuffer] = None,
) -> AdminNlpSynonymReviewResponse:
    """Approve or reject a candidate symptom phrase in the dynamic ontology and audit."""
    ont = ontology_manager or DynamicOntologyManager.get_instance()
    buf = unmapped_buffer or UnmappedPhraseBuffer.get_instance(ontology_manager=ont)

    clean_phrase = phrase.strip().lower()
    if not clean_phrase:
        raise ValueError("Phrase must not be empty.")

    clean_canonical = canonical_symptom.strip().lower() if canonical_symptom else None

    if action == "approve":
        if not clean_canonical:
            raise ValueError("'canonical_symptom' is required when action='approve'.")

        # Validate against known canonical symptoms if RealtimePredictor is initialized
        predictor = RealtimePredictor._instance
        if predictor is not None and getattr(predictor, "_nlp_extractor", None) is not None:
            known = predictor._nlp_extractor.known_symptoms
            if known and clean_canonical not in known:
                raise ValueError(f"Unknown canonical symptom '{clean_canonical}'.")

        registered = ont.register_synonym(
            phrase=clean_phrase,
            canonical_symptom=clean_canonical,
            clinical_notes=clinical_notes,
            source=f"admin:{admin_user_id}",
        )
        if not registered:
            raise ValueError("Unable to register dynamic synonym.")
        buf.resolve_unmapped_phrase(clean_phrase)

        if predictor is not None and getattr(predictor, "_nlp_extractor", None) is not None:
            predictor._nlp_extractor.reload_dynamic_synonyms()
        status_label = "approved"
    else:
        resolved = buf.resolve_unmapped_phrase(clean_phrase)
        ont.remove_synonym(clean_phrase)
        if (
            RealtimePredictor._instance is not None
            and getattr(RealtimePredictor._instance, "_nlp_extractor", None) is not None
        ):
            RealtimePredictor._instance._nlp_extractor.reload_dynamic_synonyms()
        status_label = "rejected" if resolved else "dismissed"

    total_dynamic = len(ont.get_synonyms())
    audit_entry = record_admin_action(
        db,
        admin_user_id=admin_user_id,
        action=f"nlp.synonym_{action}",
        target_type="nlp_ontology",
        target_id=clean_phrase,
        details={
            "action": action,
            "canonical_symptom": clean_canonical,
            "clinical_notes": clinical_notes,
            "total_dynamic_synonyms": total_dynamic,
        },
        outcome="success",
    )

    return AdminNlpSynonymReviewResponse(
        status=status_label,
        action=action,
        phrase=clean_phrase,
        canonical_symptom=clean_canonical,
        total_dynamic_synonyms=total_dynamic,
        audit_log_id=audit_entry.id,
    )


def get_llm_telemetry(llm_service: Optional[LLMService] = None) -> AdminLlmTelemetryResponse:
    """Return aggregated LLM request volume, latency, token usage, errors, and fallback metrics."""
    service = llm_service or get_llm_service()
    provider_status = service.get_provider_status()
    tracker_snapshot = get_llm_telemetry_tracker().snapshot()

    status_providers: Dict[str, Dict[str, object]] = provider_status.get("providers", {})
    telemetry_providers: Dict[str, Dict[str, object]] = tracker_snapshot.get("providers", {})

    merged_providers: Dict[str, AdminLlmProviderTelemetry] = {}
    for pname in ("groq", "gemini", "ollama", "mock"):
        p_status = status_providers.get(pname, {})
        p_stats = telemetry_providers.get(pname, {})
        merged_providers[pname] = AdminLlmProviderTelemetry(
            available=bool(p_status.get("available", False)),
            requests=int(p_stats.get("requests", 0)),
            errors=int(p_stats.get("errors", 0)),
            rate_limits=int(p_stats.get("rate_limits", 0)),
            total_tokens=int(p_stats.get("total_tokens", 0)),
            avg_latency_ms=float(p_stats.get("avg_latency_ms", 0.0)),
        )

    return AdminLlmTelemetryResponse(
        configured_default=str(provider_status.get("configured_default", "mock")),
        cache_backend=str(provider_status.get("cache_backend", "in_memory")),
        cache_enabled=bool(provider_status.get("cache_enabled", True)),
        total_requests=int(tracker_snapshot["total_requests"]),
        cache_hits=int(tracker_snapshot["cache_hits"]),
        cache_hit_rate=float(tracker_snapshot["cache_hit_rate"]),
        total_errors=int(tracker_snapshot["total_errors"]),
        error_rate=float(tracker_snapshot["error_rate"]),
        fallback_count=int(tracker_snapshot["fallback_count"]),
        rate_limit_count=int(tracker_snapshot["rate_limit_count"]),
        avg_latency_ms=float(tracker_snapshot["avg_latency_ms"]),
        total_tokens=int(tracker_snapshot["total_tokens"]),
        providers=merged_providers,
    )
