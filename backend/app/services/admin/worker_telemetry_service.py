"""Parallel and distributed worker telemetry and React Flow DAG builder (Step 16.6)."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Tuple

from sqlalchemy.orm import Session

from app.database.models import AgentOutput, AnalysisSession, DebateEventRecord
from app.database.repositories import AdminWorkerRepository
from app.schemas.admin import (
    AdminWorkerItem,
    AdminWorkerJobDagResponse,
    AdminWorkersResponse,
    WorkerDagEdge,
    WorkerDagNode,
    WorkerDagNodeData,
)
from app.services.admin.clinical_audit_service import mask_patient_id
from app.tasks.celery_app import celery_health_check

# Canonical LangGraph clinical pipeline nodes and positions for React Flow rendering.
_DAG_TOPOLOGY: List[Tuple[str, str, str, float, float]] = [
    ("symptom_node", "Symptom Agent", "domain_agent", 80.0, 40.0),
    ("medical_history_node", "Medical History Agent", "domain_agent", 80.0, 160.0),
    ("laboratory_node", "Laboratory Agent", "domain_agent", 80.0, 280.0),
    ("risk_prediction_node", "Risk Prediction Ensemble", "ensemble", 340.0, 160.0),
    ("contradiction_node", "Contradiction Detector", "consensus", 600.0, 160.0),
    ("debate_node", "Adversarial Debate", "consensus", 840.0, 160.0),
    ("recalibration_node", "Confidence Recalibration", "consensus", 1080.0, 160.0),
    ("consensus_node", "Consensus Resolution", "consensus", 1320.0, 160.0),
    ("trajectory_node", "Disease Trajectory", "forecasting", 1560.0, 80.0),
    ("counterfactual_node", "Counterfactual Simulator", "forecasting", 1560.0, 240.0),
    ("explainability_node", "Explainability Graph", "explainability", 1800.0, 160.0),
]

_DAG_EDGES: List[Tuple[str, str]] = [
    ("symptom_node", "risk_prediction_node"),
    ("medical_history_node", "risk_prediction_node"),
    ("laboratory_node", "risk_prediction_node"),
    ("risk_prediction_node", "contradiction_node"),
    ("contradiction_node", "debate_node"),
    ("debate_node", "recalibration_node"),
    ("recalibration_node", "consensus_node"),
    ("consensus_node", "trajectory_node"),
    ("trajectory_node", "counterfactual_node"),
    ("counterfactual_node", "explainability_node"),
]

_AGENT_ROLE_TO_NODE = {
    "symptom_agent": "symptom_node",
    "medical_history_agent": "medical_history_node",
    "laboratory_agent": "laboratory_node",
    "risk_prediction_agent": "risk_prediction_node",
    "consensus_agent": "consensus_node",
    "explainability_agent": "explainability_node",
}


def get_workers_telemetry(db: Session) -> AdminWorkersResponse:
    """Return unified Celery and LangGraph worker telemetry (mpi4py schema-ready)."""
    repo = AdminWorkerRepository(db)
    active_sessions = repo.list_active_sessions()
    running_sessions = [s for s in active_sessions if s.status == "running"]
    pending_sessions = [s for s in active_sessions if s.status in ("pending", "retrying")]

    celery_info = celery_health_check()
    now = datetime.now(timezone.utc)
    workers: List[AdminWorkerItem] = []

    live_worker_names = celery_info.get("workers") or []
    if live_worker_names:
        per_worker_active = int(celery_info.get("active_tasks", 0))
        per_worker_reserved = int(celery_info.get("reserved_tasks", 0))
        for idx, name in enumerate(live_worker_names):
            workers.append(
                AdminWorkerItem(
                    worker_id=str(name),
                    runtime_type="celery",
                    status="online",
                    active_tasks=per_worker_active if idx == 0 else 0,
                    reserved_tasks=per_worker_reserved if idx == 0 else 0,
                    last_heartbeat=now,
                    metadata={
                        "registered_task_available": bool(
                            celery_info.get("registered_task_available", False)
                        ),
                        "broker_connected": bool(celery_info.get("broker_connected", False)),
                    },
                )
            )
    else:
        workers.append(
            AdminWorkerItem(
                worker_id="celery-control-plane",
                runtime_type="celery",
                status=str(celery_info.get("status", "unknown")),
                active_tasks=int(celery_info.get("active_tasks", 0)),
                reserved_tasks=int(celery_info.get("reserved_tasks", 0)),
                last_heartbeat=now if celery_info.get("broker_connected") else None,
                metadata={
                    "broker_configured": bool(celery_info.get("broker_configured", False)),
                    "task_always_eager": bool(celery_info.get("task_always_eager", False)),
                },
            )
        )

    latest_heartbeat = (
        max((s.updated_at for s in active_sessions if s.updated_at is not None), default=now)
    )
    workers.append(
        AdminWorkerItem(
            worker_id="langgraph-orchestrator",
            runtime_type="langgraph",
            status="busy" if running_sessions else "idle",
            active_tasks=len(running_sessions),
            reserved_tasks=len(pending_sessions),
            last_heartbeat=latest_heartbeat,
            metadata={
                "active_session_ids": [s.id for s in running_sessions[:20]],
            },
        )
    )

    return AdminWorkersResponse(
        workers=workers,
        celery_health=celery_info,
        active_jobs_count=len(running_sessions),
        pending_jobs_count=len(pending_sessions),
        supported_runtimes=["celery", "langgraph", "mpi4py"],
        mpi4py_configured=False,
    )


def _resolve_node_status(
    node_id: str,
    session: AnalysisSession,
    outputs_by_node: Dict[str, AgentOutput],
    events_by_type: Dict[str, List[DebateEventRecord]],
) -> str:
    if node_id in outputs_by_node:
        return "completed"
    if session.status == "completed":
        return "completed"

    phase = (session.current_phase or "").lower()
    if node_id == "contradiction_node" and "contradiction" in events_by_type:
        return "completed"
    if node_id == "debate_node" and events_by_type.get("debate_started"):
        return "completed" if session.consensus_verdict else ("failed" if session.status == "failed" else "running")
    if node_id == "trajectory_node" and session.disease_trajectory is not None:
        return "completed"
    if node_id == "counterfactual_node" and session.counterfactuals is not None:
        return "completed"
    if node_id == "explainability_node" and session.reasoning_graph is not None:
        return "completed"

    if session.status == "failed":
        if phase and node_id.startswith(phase.split(":")[0]):
            return "failed"
        return "skipped"

    if session.status == "running" and phase and phase.startswith(node_id.replace("_node", "")):
        return "running"

    return "pending"


def get_worker_job_dag(db: Session, *, job_id: str) -> AdminWorkerJobDagResponse:
    """Build React Flow compatible execution DAG nodes and edges for an analysis job."""
    repo = AdminWorkerRepository(db)
    bundle = repo.get_job_bundle(job_id)
    if bundle is None:
        raise LookupError(f"Job / AnalysisSession '{job_id}' not found.")

    session, agent_outputs, debate_events = bundle

    outputs_by_node: Dict[str, AgentOutput] = {}
    for ao in agent_outputs:
        mapped_node = _AGENT_ROLE_TO_NODE.get(ao.agent_role)
        if mapped_node:
            outputs_by_node[mapped_node] = ao

    events_by_type: Dict[str, List[DebateEventRecord]] = {}
    for ev in debate_events:
        events_by_type.setdefault(ev.event_type, []).append(ev)

    nodes: List[WorkerDagNode] = []
    node_status_map: Dict[str, str] = {}

    for node_id, label, node_type, pos_x, pos_y in _DAG_TOPOLOGY:
        node_status = _resolve_node_status(node_id, session, outputs_by_node, events_by_type)
        node_status_map[node_id] = node_status
        ao = outputs_by_node.get(node_id)
        nodes.append(
            WorkerDagNode(
                id=node_id,
                type="default",
                position={"x": pos_x, "y": pos_y},
                data=WorkerDagNodeData(
                    label=label,
                    node_type=node_type,
                    status=node_status,
                    confidence=ao.confidence if ao else None,
                    round_number=ao.round_number if ao else None,
                    details={
                        "agent_role": ao.agent_role if ao else None,
                        "confidence_delta": ao.confidence_delta if ao else None,
                    },
                ),
            )
        )

    edges: List[WorkerDagEdge] = []
    for source, target in _DAG_EDGES:
        animated = node_status_map.get(target) == "running"
        edges.append(
            WorkerDagEdge(
                id=f"e-{source}-{target}",
                source=source,
                target=target,
                animated=animated,
            )
        )

    runtime_type: str = "celery" if str(session.current_phase or "").startswith("running:") else "langgraph"

    return AdminWorkerJobDagResponse(
        job_id=session.id,
        patient_ref=mask_patient_id(session.user_id),
        status=session.status,
        current_phase=session.current_phase,
        progress_percent=int(session.progress_percent or 0),
        runtime_type=runtime_type,  # type: ignore[arg-type]
        nodes=nodes,
        edges=edges,
        created_at=session.created_at,
        updated_at=session.updated_at,
        completed_at=session.completed_at,
    )
