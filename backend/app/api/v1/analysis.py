"""Analysis & Explainability API endpoints (Step 13.1)."""

from datetime import datetime, timezone
import logging
import time
from typing import Any, Dict, List, Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query, status
from sqlalchemy import or_, update
from sqlalchemy.orm import Session

from app.agents.explainability_agent import ExplainabilityAgent, compute_source_hash
from app.core.security import get_current_user
from app.database.models import AnalysisSession, PatientProfile, User
from app.database.repositories import DebateEventRepository
from app.database.session import get_db
from app.schemas.analysis import (
    REASONING_GRAPH_SCHEMA_VERSION,
    AnalysisCounterfactualResponse,
    AnalysisDebateResponse,
    AnalysisHistoryItem,
    AnalysisRunRequest,
    AnalysisRunResponse,
    AnalysisStartRequest,
    AnalysisStartResponse,
    AnalysisStatusResponse,
    ExplainabilityExportRequest,
    ExplainabilityExportResponse,
    ReasoningGraphSchema,
)
from app.services.analysis_orchestrator import (
    get_latest_patient_analysis,
    get_patient_analysis_counterfactual,
    get_patient_analysis_debate,
    get_patient_analysis_result,
    get_patient_analysis_status,
    list_patient_analysis_history,
    run_full_patient_analysis,
    start_async_patient_analysis,
)

logger = logging.getLogger("api.analysis")
router = APIRouter(prefix="/analysis", tags=["Analysis & Explainability"])


@router.post(
    "/start",
    response_model=AnalysisStartResponse,
    status_code=status.HTTP_202_ACCEPTED,
    summary="Queue asynchronous multi-agent analysis via Celery or BackgroundTasks (Step 17.1)",
)
def start_analysis(
    background_tasks: BackgroundTasks,
    request: Optional[AnalysisStartRequest] = None,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AnalysisStartResponse:
    """Create a queued AnalysisSession and dispatch execution asynchronously."""
    req = request or AnalysisStartRequest()
    try:
        return start_async_patient_analysis(
            current_user,
            db,
            symptom_report_id=req.symptom_report_id,
            include_latest_labs=req.include_latest_labs,
            include_medical_history=req.include_medical_history,
            include_consensus=req.include_consensus,
            provider=req.provider,
            background_tasks=background_tasks,
        )
    except PermissionError as exc:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc))


@router.get(
    "/{session_id}/status",
    response_model=AnalysisStatusResponse,
    summary="Poll background analysis session status and progress (Step 17.1)",
)
def get_analysis_status(
    session_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AnalysisStatusResponse:
    """Return authoritative session status and progress for the owning user."""
    try:
        return get_patient_analysis_status(session_id, current_user, db)
    except PermissionError as exc:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc))


@router.get(
    "/{session_id}/result",
    response_model=AnalysisRunResponse,
    summary="Retrieve complete persisted multi-agent analysis result (Step 17.2)",
)
def get_analysis_result(
    session_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AnalysisRunResponse:
    """Return complete AnalysisSession result bundle for the owning user."""
    try:
        return get_patient_analysis_result(session_id, current_user, db)
    except PermissionError as exc:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc))


@router.get(
    "/{session_id}/debate",
    response_model=AnalysisDebateResponse,
    summary="Retrieve turn-by-turn debate transcript and events (Step 17.2)",
)
def get_analysis_debate(
    session_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AnalysisDebateResponse:
    """Return debate transcript, contradictions, recalibration, and debate events."""
    try:
        return get_patient_analysis_debate(session_id, current_user, db)
    except PermissionError as exc:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc))


@router.get(
    "/{session_id}/counterfactual",
    response_model=AnalysisCounterfactualResponse,
    summary="Retrieve persisted counterfactual lifestyle simulations (Step 17.2)",
)
def get_analysis_counterfactual(
    session_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AnalysisCounterfactualResponse:
    """Return counterfactual scenarios and baseline trajectory for the owning user."""
    try:
        return get_patient_analysis_counterfactual(session_id, current_user, db)
    except PermissionError as exc:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc))


@router.post(
    "/run",
    response_model=AnalysisRunResponse,
    status_code=status.HTTP_200_OK,
    summary="Run end-to-end multi-agent assessment, consensus, and explainability pipeline",
)
def run_patient_analysis(
    request: Optional[AnalysisRunRequest] = None,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AnalysisRunResponse:
    """Load stored patient DB records, execute ML + LangGraph consensus, and persist results."""
    req = request or AnalysisRunRequest()
    try:
        return run_full_patient_analysis(
            current_user,
            db,
            include_consensus=req.include_consensus,
            provider=req.provider,
        )
    except Exception as exc:
        logger.exception("End-to-end /analysis/run failed for user=%s", current_user.id)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Analysis execution failed: {exc}",
        )


@router.get(
    "/latest",
    response_model=AnalysisRunResponse,
    summary="Retrieve the latest persisted AnalysisSession for the authenticated user",
)
def get_latest_analysis(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AnalysisRunResponse:
    result = get_latest_patient_analysis(current_user, db)
    if result is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No analysis sessions found for user.",
        )
    return result


@router.get(
    "/history",
    response_model=List[AnalysisHistoryItem],
    summary="List recent persisted AnalysisSessions for the authenticated user",
)
def get_analysis_history(
    limit: int = Query(20, ge=1, le=100),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> List[AnalysisHistoryItem]:
    return list_patient_analysis_history(current_user, db, limit=limit)


@router.post(
    "/explainability/export",
    response_model=ExplainabilityExportResponse,
    summary="Export a Flutter graphview clinical reasoning graph (Step 13.1)",
)
def export_reasoning_graph(
    request: ExplainabilityExportRequest,
    current_user: User = Depends(get_current_user),
) -> ExplainabilityExportResponse:
    """Export grounded specialist, evidence, contradiction, and consensus nodes/edges."""
    t0 = time.perf_counter()
    agent = ExplainabilityAgent()
    graph = agent.export_reasoning_graph(
        session_id=request.session_id,
        agent_outputs=request.agent_outputs,
        contradiction_result=request.contradiction_result,
        debate_transcript=request.debate_transcript,
        recalibration_result=request.recalibration_result,
        consensus_resolution=request.consensus_resolution,
        debate_event_refs=request.debate_event_refs,
        verification_mode="client_supplied_unverified",
    )
    elapsed_ms = round((time.perf_counter() - t0) * 1000, 2)
    return ExplainabilityExportResponse(
        status="success",
        execution_time_ms=elapsed_ms,
        reasoning_graph=graph,
    )


@router.get(
    "/{session_id}/reasoning-graph",
    response_model=ReasoningGraphSchema,
    summary="Retrieve or generate the Flutter graphview reasoning graph for an AnalysisSession",
)
def get_session_reasoning_graph(
    session_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ReasoningGraphSchema:
    """Return fresh persisted reasoning_graph or compute & persist idempotently."""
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

    serialized_outputs: List[Dict[str, Any]] = [
        {
            "agent_role": ao.agent_role,
            "findings": ao.findings,
            "confidence": ao.confidence,
            "reasoning_chain": ao.reasoning_chain or [],
            "evidence": ao.evidence or [],
            "challenges": ao.challenges or [],
        }
        for ao in (session_record.agent_outputs or [])
    ]

    debate_summary = session_record.debate_summary or {}
    contradiction_res = debate_summary.get("contradiction_result")
    debate_tr = debate_summary.get("debate_transcript")
    recal_res = debate_summary.get("recalibration_result")
    consensus_verdict = session_record.consensus_verdict

    event_rows = DebateEventRepository(db).list_events_after(
        session_id=session_record.id, after_sequence=0, limit=500
    )
    event_refs = [
        {
            "event_id": ev.id,
            "sequence_number": ev.sequence_number,
            "event_type": ev.event_type,
        }
        for ev in event_rows
    ]

    clinical_ctx = {
        "symptom_report_id": session_record.symptom_report_id,
        "urgency_level": session_record.urgency_level,
        "consensus_score": session_record.consensus_score,
    }
    expected_hash = compute_source_hash(
        agent_outputs=serialized_outputs,
        contradiction_result=contradiction_res,
        debate_transcript=debate_tr,
        recalibration_result=recal_res,
        consensus_resolution=consensus_verdict,
        debate_event_refs=event_refs,
        clinical_context=clinical_ctx,
    )

    observed_hash = session_record.reasoning_graph_source_hash
    observed_version = session_record.reasoning_graph_version

    # Zero-write fast path when cached graph matches current schema version & source provenance
    if (
        isinstance(session_record.reasoning_graph, dict)
        and session_record.reasoning_graph.get("nodes")
        and observed_version == REASONING_GRAPH_SCHEMA_VERSION
        and observed_hash == expected_hash
    ):
        try:
            return ReasoningGraphSchema(**session_record.reasoning_graph)
        except Exception as exc:
            logger.warning("Invalid cached reasoning_graph for session %s; regenerating: %s", session_record.id, exc)

    agent = ExplainabilityAgent()
    graph = agent.export_reasoning_graph(
        session_id=session_record.id,
        agent_outputs=serialized_outputs,
        contradiction_result=contradiction_res,
        debate_transcript=debate_tr,
        recalibration_result=recal_res,
        consensus_resolution=consensus_verdict,
        debate_event_refs=event_refs,
    )
    graph.source_hash = expected_hash
    graph_payload = graph.model_dump(mode="json")

    # Compare-And-Swap + Clinical Source-Data Race Guard:
    # Re-verify current source hash in DB before committing so stale inputs cannot overwrite/persist.
    try:
        db.expire_all()
        fresh_sess = (
            db.query(AnalysisSession)
            .filter(AnalysisSession.id == session_id)
            .with_for_update()
            .first()
        )
        fresh_updated_at = fresh_sess.updated_at if fresh_sess is not None else None
        if fresh_sess is not None:
            fresh_outputs = [
                {
                    "agent_role": ao.agent_role,
                    "findings": ao.findings,
                    "confidence": ao.confidence,
                    "reasoning_chain": ao.reasoning_chain or [],
                    "evidence": ao.evidence or [],
                    "challenges": ao.challenges or [],
                }
                for ao in (fresh_sess.agent_outputs or [])
            ]
            fresh_ds = fresh_sess.debate_summary or {}
            fresh_events = [
                {
                    "event_id": ev.id,
                    "sequence_number": ev.sequence_number,
                    "event_type": ev.event_type,
                }
                for ev in DebateEventRepository(db).list_events_after(session_id=fresh_sess.id, after_sequence=0, limit=500)
                if ev.session_id == fresh_sess.id and ev.event_type != "stream_degraded"
            ]
            fresh_hash = compute_source_hash(
                agent_outputs=fresh_outputs,
                contradiction_result=fresh_ds.get("contradiction_result"),
                debate_transcript=fresh_ds.get("debate_transcript"),
                recalibration_result=fresh_ds.get("recalibration_result"),
                consensus_resolution=fresh_sess.consensus_verdict,
                debate_event_refs=fresh_events,
                clinical_context={
                    "symptom_report_id": fresh_sess.symptom_report_id,
                    "urgency_level": fresh_sess.urgency_level,
                    "consensus_score": fresh_sess.consensus_score,
                },
            )
            if fresh_hash != expected_hash:
                logger.warning(
                    "Clinical source data changed mid-flight for session %s; skipping stale graph persistence",
                    session_id,
                )
                return graph

        hash_cond = (
            AnalysisSession.reasoning_graph_source_hash.is_(None)
            if observed_hash is None
            else AnalysisSession.reasoning_graph_source_hash == observed_hash
        )
        ver_cond = (
            AnalysisSession.reasoning_graph_version.is_(None)
            if observed_version is None
            else AnalysisSession.reasoning_graph_version == observed_version
        )
        where_clauses = [AnalysisSession.id == session_id, hash_cond, ver_cond]
        if fresh_updated_at is not None:
            where_clauses.append(AnalysisSession.updated_at == fresh_updated_at)
        stmt = (
            update(AnalysisSession)
            .where(*where_clauses)
            .values(
                reasoning_graph=graph_payload,
                reasoning_graph_version=REASONING_GRAPH_SCHEMA_VERSION,
                reasoning_graph_source_hash=expected_hash,
                reasoning_graph_updated_at=datetime.now(timezone.utc),
            )
        )
        result = db.execute(stmt)
        if getattr(result, "rowcount", 1) == 0:
            db.rollback()
            logger.warning(
                "CAS update affected 0 rows for session %s; concurrent source update preserved",
                session_id,
            )
            return graph
        db.commit()
    except Exception as exc:
        db.rollback()
        logger.warning(
            "Non-fatal reasoning_graph persistence failure for session %s: %s",
            session_id,
            exc,
        )

    return graph
