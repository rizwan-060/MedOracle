"""Analysis & Explainability API endpoints (Step 13.1)."""

import time
from typing import Any, Dict, List
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.agents.explainability_agent import ExplainabilityAgent
from app.core.security import get_current_user
from app.database.models import AnalysisSession, PatientProfile, User
from app.database.session import get_db
from app.schemas.analysis import (
    ExplainabilityExportRequest,
    ExplainabilityExportResponse,
    ReasoningGraphSchema,
)

router = APIRouter(prefix="/analysis", tags=["Analysis & Explainability"])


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
    """Return persisted reasoning_graph or build & persist it from session outputs."""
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

    if isinstance(session_record.reasoning_graph, dict) and session_record.reasoning_graph.get("nodes"):
        return ReasoningGraphSchema(**session_record.reasoning_graph)

    serialized_outputs: List[Dict[str, Any]] = []
    for ao in session_record.agent_outputs or []:
        serialized_outputs.append(
            {
                "agent_role": ao.agent_role,
                "findings": ao.findings,
                "confidence": ao.confidence,
                "reasoning_chain": ao.reasoning_chain or [],
                "evidence": ao.evidence or [],
                "challenges": ao.challenges or [],
            }
        )

    debate_summary = session_record.debate_summary or {}
    agent = ExplainabilityAgent()
    graph = agent.export_reasoning_graph(
        session_id=session_record.id,
        agent_outputs=serialized_outputs,
        contradiction_result=debate_summary.get("contradiction_result"),
        debate_transcript=debate_summary.get("debate_transcript"),
        recalibration_result=debate_summary.get("recalibration_result"),
        consensus_resolution=session_record.consensus_verdict,
    )
    session_record.reasoning_graph = graph.model_dump(mode="json")
    db.commit()
    return graph

