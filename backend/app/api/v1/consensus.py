"""Consensus & Multi-Agent Debate APIs (Step 12).

Provides standalone endpoints for:
1. Contradiction Detection Engine (/api/v1/consensus/contradictions/test) [Sub-Step 12.1]
2. Multi-Agent Adversarial Debate Protocol (/api/v1/consensus/debate/test) [Sub-Step 12.2]
3. Consensus Resolution & Debate Transcript (/api/v1/consensus/verdict/test) [Sub-Step 12.4]
"""

import asyncio
import logging
import time
from typing import AsyncGenerator, Optional
from fastapi import APIRouter, Depends, Header, HTTPException, Request, status
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session

from app.agents.consensus.consensus_resolver import ConsensusResolver
from app.agents.consensus.contradiction_detector import ContradictionDetector
from app.agents.consensus.debate_protocol import DebateProtocolEngine
from app.agents.consensus.recalibration import ConfidenceRecalibrator
from app.core.security import get_current_user, validate_patient_access
from app.database.models import User
from app.database.session import get_db
from sqlalchemy.orm import Session

from app.schemas.consensus import (
    AuditDebateTranscript,
    ConsensusResolutionRequest,
    ConsensusResolutionResponse,
    ConsensusResolutionResult,
    ContradictionTestRequest,
    ContradictionTestResponse,
    DebateTestRequest,
    DebateTestResponse,
    RecalibrationTestRequest,
    RecalibrationTestResponse,
)

logger = logging.getLogger("consensus_api")

router = APIRouter(prefix="/consensus", tags=["Consensus & Multi-Agent Debate"])


@router.post(
    "/contradictions/test",
    response_model=ContradictionTestResponse,
    summary="Evaluate multi-agent clinical hypotheses for physiological contradictions",
)
def test_contradiction_detection(
    payload: ContradictionTestRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ContradictionTestResponse:
    """Evaluate multi-agent clinical hypotheses against the Contradiction Matrix."""
    """Evaluate multi-agent clinical hypotheses against the Contradiction Matrix.

    Evaluates:
    - Subjective symptoms vs. objective biomarkers (e.g. acute chest pain vs. normal troponin/ECG).
    - Longitudinal medication adherence vs. uncontrolled laboratory endpoints (e.g. statins vs. LDL >= 190).
    - Deterministic cohort equations vs. machine learning risk classifiers (e.g. Framingham vs ML gap >= 25%).
    - Generates targeted debate challenges for contradictory agent pairs.
    - Computes mathematical preliminary Epistemic Doubt Score (0.00 to 1.00).
    """
    validate_patient_access(payload.patient_id, current_user, db)
    start_time = time.perf_counter()
    try:
        detector = ContradictionDetector(default_disagreement_threshold=payload.disagreement_threshold)
        result = detector.evaluate_contradictions(
            symptoms_data=payload.symptoms_data,
            medical_history_data=payload.medical_history_data,
            laboratory_data=payload.laboratory_data,
            clinical_scores=payload.clinical_scores,
            ml_predictions=payload.ml_predictions,
            agent_outputs=payload.agent_outputs,
            session_id=payload.session_id,
            patient_id=payload.patient_id,
            disagreement_threshold=payload.disagreement_threshold,
        )

        execution_time_ms = round((time.perf_counter() - start_time) * 1000, 2)

        return ContradictionTestResponse(
            status="success",
            result=result,
            execution_time_ms=execution_time_ms,
        )
    except HTTPException:
        raise
    except Exception as exc:
        logger.error("Contradiction detection failed: %s", exc, exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Contradiction detection failed: {str(exc)}",
        ) from exc


@router.post(
    "/debate/test",
    response_model=DebateTestResponse,
    summary="Execute multi-agent adversarial debate protocol and cross-examination (Sub-Step 12.2)",
)
def test_adversarial_debate(
    payload: DebateTestRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DebateTestResponse:
    """Execute the two-round multi-agent adversarial debate protocol."""
    """Execute the two-round multi-agent adversarial debate protocol.

    Workflow:
    1. Evaluates multi-agent hypotheses against the Contradiction Matrix.
    2. Round 1: Formulates targeted cross-domain adversarial challenges (excluding incomparable predictions).
    3. Round 2: Routes challenges to agents for evidence-grounded rebuttals, revisions, or formal concessions.
    4. Evaluates qualitative narrative findings using Natural Language Inference (NLI).
    5. Enforces strict maximum 2-round termination and convergence detection.
    6. Returns complete auditable DebateTranscript.
    """
    validate_patient_access(payload.patient_id, current_user, db)
    start_time = time.perf_counter()
    try:
        # Step 1: Detect contradictions
        detector = ContradictionDetector(default_disagreement_threshold=payload.disagreement_threshold)
        contradiction_result = detector.evaluate_contradictions(
            symptoms_data=payload.symptoms_data,
            medical_history_data=payload.medical_history_data,
            laboratory_data=payload.laboratory_data,
            clinical_scores=payload.clinical_scores,
            ml_predictions=payload.ml_predictions,
            agent_outputs=payload.agent_outputs,
            session_id=payload.session_id,
            patient_id=payload.patient_id,
            disagreement_threshold=payload.disagreement_threshold,
        )

        # Step 2: Execute two-round adversarial debate
        engine = DebateProtocolEngine(max_rounds=2)
        transcript = engine.execute_debate(
            contradiction_result=contradiction_result,
            agent_outputs=payload.agent_outputs,
            symptoms_data=payload.symptoms_data,
            medical_history_data=payload.medical_history_data,
            laboratory_data=payload.laboratory_data,
            clinical_scores=payload.clinical_scores,
            ml_predictions=payload.ml_predictions,
            session_id=payload.session_id,
            patient_id=payload.patient_id,
        )

        execution_time_ms = round((time.perf_counter() - start_time) * 1000, 2)

        return DebateTestResponse(
            status="success",
            contradiction_result=contradiction_result,
            debate_transcript=transcript,
            execution_time_ms=execution_time_ms,
        )
    except HTTPException:
        raise
    except Exception as exc:
        logger.error("Adversarial debate protocol failed: %s", exc, exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Adversarial debate protocol failed: {str(exc)}",
        ) from exc


@router.post(
    "/recalibrate",
    response_model=RecalibrationTestResponse,
    summary="Execute Mathematical Confidence Recalibration & Epistemic Doubt Scoring (Sub-Step 12.3)",
)
def test_confidence_recalibration(
    payload: RecalibrationTestRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> RecalibrationTestResponse:
    """Execute Mathematical Confidence Recalibration & Epistemic Doubt Scoring."""
    """Execute Mathematical Confidence Recalibration & Epistemic Doubt Scoring.

    1. Evaluates contradictions (or uses supplied contradiction_matrix).
    2. Runs Adversarial Debate Protocol (or uses supplied debate_transcript).
    3. Calculates positive evidence grounding multiplier (+5% to +15%).
    4. Calculates claim-specific unresolved contradiction penalties (-10% to -25%).
    5. Applies missing essential evidence confidence ceiling (capped at 40.0%).
    6. Computes bounded Global Epistemic Doubt Score (0.0 to 1.0).
    7. Returns complete auditable ConfidenceRecalibrationResult.
    """
    validate_patient_access(payload.patient_id, current_user, db)
    start_time = time.perf_counter()
    try:
        # Step 1: Detect contradictions if not supplied
        if payload.contradiction_matrix:
            contradiction_result = payload.contradiction_matrix
        else:
            detector = ContradictionDetector(default_disagreement_threshold=payload.disagreement_threshold)
            contradiction_result = detector.evaluate_contradictions(
                symptoms_data=payload.symptoms_data,
                medical_history_data=payload.medical_history_data,
                laboratory_data=payload.laboratory_data,
                clinical_scores=payload.clinical_scores,
                ml_predictions=payload.ml_predictions,
                agent_outputs=payload.agent_outputs,
                session_id=payload.session_id,
                patient_id=payload.patient_id,
                disagreement_threshold=payload.disagreement_threshold,
            )

        # Step 2: Execute debate protocol if not supplied
        if payload.debate_transcript:
            debate_transcript = payload.debate_transcript
        else:
            debate_engine = DebateProtocolEngine(max_rounds=2)
            debate_transcript = debate_engine.execute_debate(
                contradiction_result=contradiction_result,
                agent_outputs=payload.agent_outputs,
                symptoms_data=payload.symptoms_data,
                medical_history_data=payload.medical_history_data,
                laboratory_data=payload.laboratory_data,
                clinical_scores=payload.clinical_scores,
                ml_predictions=payload.ml_predictions,
                session_id=payload.session_id,
                patient_id=payload.patient_id,
            )

        # Step 3: Run Confidence Recalibrator
        recalibrator = ConfidenceRecalibrator()
        recalibration_result = recalibrator.recalibrate_panel(
            agent_outputs=payload.agent_outputs,
            contradiction_matrix=contradiction_result,
            debate_transcript=debate_transcript,
            symptoms_data=payload.symptoms_data,
            medical_history_data=payload.medical_history_data,
            laboratory_data=payload.laboratory_data,
            clinical_scores=payload.clinical_scores,
            ml_predictions=payload.ml_predictions,
            session_id=payload.session_id,
            patient_id=payload.patient_id,
        )

        execution_time_ms = round((time.perf_counter() - start_time) * 1000, 2)

        return RecalibrationTestResponse(
            status="success",
            contradiction_result=contradiction_result,
            debate_transcript=debate_transcript,
            recalibration_result=recalibration_result,
            execution_time_ms=execution_time_ms,
        )
    except HTTPException:
        raise
    except Exception as exc:
        logger.error("Confidence recalibration failed: %s", exc, exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Confidence recalibration failed: {str(exc)}",
        ) from exc


# =============================================================================
# Sub-Step 12.4: Consensus Resolution & Audit Debate Transcript Endpoints
# =============================================================================

@router.post(
    "/resolve",
    response_model=ConsensusResolutionResponse,
    summary="Execute multi-agent consensus resolution and generate audit debate transcript (Sub-Step 12.4)",
)
def resolve_consensus_endpoint(
    payload: ConsensusResolutionRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ConsensusResolutionResponse:
    """Execute claim-level consensus resolution, aggregate overall outcome, and generate immutable audit transcript.

    1. Enforces tenant isolation via validate_patient_access.
    2. Runs contradiction detection, adversarial debate, and confidence recalibration (if not supplied).
    3. Evaluates claim-level consensus states: SUPPORTED, PROVISIONAL, CONFLICTING, UNRESOLVED, INSUFFICIENT_EVIDENCE, UNSUPPORTED, WITHDRAWN.
    4. Extracts critical clinical safety overrides independently of consensus.
    5. Aggregates multi-claim overall outcome without simple majority voting.
    6. Constructs immutable, traceable AuditDebateTranscript.
    """
    validate_patient_access(payload.patient_id, current_user, db)
    start_time = time.perf_counter()
    try:
        resolver = ConsensusResolver()
        result = resolver.resolve_consensus(
            recalibration_result=payload.recalibration_result,
            contradiction_matrix=payload.contradiction_matrix,
            debate_transcript=payload.debate_transcript,
            agent_outputs=payload.agent_outputs,
            symptoms_data=payload.symptoms_data,
            medical_history_data=payload.medical_history_data,
            laboratory_data=payload.laboratory_data,
            clinical_scores=payload.clinical_scores,
            ml_predictions=payload.ml_predictions,
            session_id=payload.session_id,
            analysis_id=payload.analysis_id,
            patient_id=payload.patient_id,
            disagreement_threshold=payload.disagreement_threshold,
        )

        execution_time_ms = round((time.perf_counter() - start_time) * 1000, 2)

        return ConsensusResolutionResponse(
            status="success",
            resolution=result,
            execution_time_ms=execution_time_ms,
        )
    except Exception as exc:
        logger.error("Consensus resolution failed: %s", exc, exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Consensus resolution failed: {str(exc)}",
        ) from exc


@router.post(
    "/verdict/test",
    response_model=ConsensusResolutionResponse,
    summary="Execute consensus resolution test endpoint (backward-compatible alias for /resolve)",
)
def test_consensus_verdict_alias(
    payload: ConsensusResolutionRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ConsensusResolutionResponse:
    """Backward-compatible test endpoint for consensus resolution."""
    return resolve_consensus_endpoint(payload, current_user, db)


@router.get(
    "/{analysis_id}/result",
    response_model=ConsensusResolutionResult,
    summary="Retrieve persisted consensus resolution result for an analysis session",
)
def get_consensus_result(
    analysis_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ConsensusResolutionResult:
    """Retrieve persisted consensus verdict for an analysis session with tenant verification."""
    from app.database.models import AnalysisSession

    session_record = db.query(AnalysisSession).filter(AnalysisSession.id == analysis_id).first()
    if not session_record:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Analysis session '{analysis_id}' not found.",
        )

    # Tenant verification
    if session_record.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Forbidden: Cannot access another user's consensus analysis.",
        )

    if not session_record.consensus_verdict:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Consensus resolution result not yet generated for session '{analysis_id}'.",
        )

    return ConsensusResolutionResult.model_validate(session_record.consensus_verdict)


@router.get(
    "/{analysis_id}/transcript",
    response_model=AuditDebateTranscript,
    summary="Retrieve immutable audit debate transcript for an analysis session",
)
def get_audit_transcript(
    analysis_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AuditDebateTranscript:
    """Retrieve immutable audit debate transcript for an analysis session with tenant verification."""
    from app.database.models import AnalysisSession

    session_record = db.query(AnalysisSession).filter(AnalysisSession.id == analysis_id).first()
    if not session_record:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Analysis session '{analysis_id}' not found.",
        )

    # Tenant verification
    if session_record.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Forbidden: Cannot access another user's debate transcript.",
        )

    # Check debate summary or consensus verdict transcript
    transcript_payload = None
    if session_record.debate_summary and isinstance(session_record.debate_summary, dict) and "transcript_id" in session_record.debate_summary:
        transcript_payload = session_record.debate_summary
    elif session_record.consensus_verdict and isinstance(session_record.consensus_verdict, dict) and "audit_transcript" in session_record.consensus_verdict:
        transcript_payload = session_record.consensus_verdict["audit_transcript"]

    if not transcript_payload:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Audit debate transcript not found for session '{analysis_id}'.",
        )

    return AuditDebateTranscript.model_validate(transcript_payload)


# =============================================================================
# Sub-Step 12.5.2: Live Agent Debate SSE Streaming & Replay Endpoint
# =============================================================================

SSE_KEEPALIVE_INTERVAL_SECONDS: float = 15.0


@router.get(
    "/sessions/{session_id}/stream",
    summary="Stream live and replayed multi-agent debate events via Server-Sent Events (Step 12.5)",
)
async def stream_debate_events(
    session_id: str,
    request: Request,
    last_event_id: Optional[str] = Header(default=None, alias="Last-Event-ID"),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> StreamingResponse:
    """Stream durable, ordered DebateEvents over SSE with Last-Event-ID catch-up replay."""
    from app.database.models import AnalysisSession, PatientProfile
    from app.database.repositories import DebateEventRepository
    from app.schemas.debate_events import DebateEvent, EventStatus, EventType
    from app.services.consensus.streaming import get_live_event_hub

    # Ownership check via User -> PatientProfile -> AnalysisSession
    # Uniform 403 prevents revealing whether a guessed session_id belongs to another tenant.
    profile = db.query(PatientProfile).filter(PatientProfile.user_id == current_user.id).first()
    session_record = db.query(AnalysisSession).filter(AnalysisSession.id == session_id).first()
    if (
        session_record is None
        or session_record.user_id != current_user.id
        or (profile is not None and profile.user_id != session_record.user_id)
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied or analysis session unavailable.",
        )

    # Parse Last-Event-ID safely
    after_seq = 0
    if last_event_id is not None:
        try:
            parsed = int(str(last_event_id).strip())
            if parsed > 0:
                after_seq = parsed
        except (ValueError, TypeError):
            after_seq = 0

    hub = get_live_event_hub()
    # Subscribe BEFORE reading DB history to avoid missing events during replay->live transition
    queue = hub.subscribe(session_id)
    repo = DebateEventRepository(db)
    historical_records = repo.list_events_after(session_id=session_id, after_sequence=after_seq, limit=1000)
    is_terminal_session = session_record.status in ("completed", "failed")

    terminal_types = {
        EventType.DEBATE_COMPLETED,
        EventType.DEBATE_FAILED,
        EventType.DEBATE_TIMED_OUT,
    }

    async def event_generator() -> AsyncGenerator[str, None]:
        import json as _json

        last_sent_seq = after_seq
        loop = asyncio.get_running_loop()
        last_activity = loop.time()
        try:
            # 1. Historical catch-up replay from durable storage
            for rec in historical_records:
                if await request.is_disconnected():
                    return
                ev = DebateEvent(
                    event_id=rec.id,
                    schema_version=rec.schema_version,
                    session_id=rec.session_id,
                    patient_id=current_user.id,
                    sequence_number=rec.sequence_number,
                    event_type=EventType(rec.event_type),
                    timestamp=rec.created_at,
                    agent_role=rec.agent_role,
                    target_agent_role=rec.target_agent_role,
                    round_number=rec.round_number,
                    claim_id=rec.claim_id,
                    evidence_references=rec.evidence_references or [],
                    status=EventStatus(rec.status),
                    payload=rec.payload or {},
                    metadata=rec.event_metadata or {},
                )
                last_sent_seq = ev.sequence_number
                last_activity = loop.time()
                yield ev.to_sse_frame()
                if ev.event_type in terminal_types:
                    return

            if is_terminal_session:
                return

            # 2. Live streaming with deduplication across replay->live handoff
            while True:
                if await request.is_disconnected():
                    return
                try:
                    item = await asyncio.wait_for(queue.get(), timeout=0.5)
                except asyncio.TimeoutError:
                    now = loop.time()
                    if now - last_activity >= SSE_KEEPALIVE_INTERVAL_SECONDS:
                        last_activity = now
                        yield ": keepalive\n\n"
                    continue

                last_activity = loop.time()
                if isinstance(item, dict) and item.get("_operational_notice"):
                    notice_data = {k: v for k, v in item.items() if k != "_operational_notice"}
                    yield f"event: stream_degraded\ndata: {_json.dumps(notice_data, separators=(',', ':'), default=str)}\n\n"
                    continue

                live_ev: DebateEvent = item
                if live_ev.sequence_number <= last_sent_seq:
                    continue
                last_sent_seq = live_ev.sequence_number
                yield live_ev.to_sse_frame()
                if live_ev.event_type in terminal_types:
                    return
        except asyncio.CancelledError:
            return
        finally:
            hub.unsubscribe(session_id, queue)

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )


