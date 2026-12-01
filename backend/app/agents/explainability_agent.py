"""Explainability Agent & Reasoning Graph Exporter for MedOracle (Step 13.1).

Transforms Step 11 specialist outputs and Step 12 consensus/debate/recalibration
artifacts into a grounded, Flutter `graphview`-compatible directed graph
(`ReasoningGraphSchema`) and structured clinical decision-support narrative.
"""

from datetime import datetime, timezone
import logging
import re
from typing import Any, Dict, List, Optional, Tuple

from app.agents.base import BaseClinicalAgent
from app.schemas.analysis import GraphEdge, GraphNode, ReasoningGraphSchema

logger = logging.getLogger("agents.explainability")

_DISCLAIMER = (
    "MedOracle is a decision-support assistant and does not provide clinical diagnosis. "
    "Consult a qualified healthcare professional."
)

_ROLE_TO_NODE_TYPE: Dict[str, str] = {
    "symptom": "symptom",
    "medical_history": "history",
    "history": "history",
    "laboratory": "lab",
    "lab": "lab",
    "risk": "risk",
}

_SEVERITY_WEIGHT: Dict[str, float] = {
    "critical": 0.95,
    "high": 0.85,
    "moderate": 0.65,
    "low": 0.40,
}


def _slugify(text: str) -> str:
    cleaned = re.sub(r"[^a-z0-9]+", "_", text.strip().lower()).strip("_")
    return cleaned[:48] or "item"


def _classify_agent_type(agent_role: str) -> str:
    lower = agent_role.lower()
    for key, node_type in _ROLE_TO_NODE_TYPE.items():
        if key in lower:
            return node_type
    return "claim"


def _clamp_confidence(value: Any) -> Optional[float]:
    if value is None:
        return None
    try:
        num = float(value)
    except (TypeError, ValueError):
        return None
    return round(max(0.0, min(100.0, num)), 2)


def _confidence_to_weight(confidence: Optional[float], default: float = 0.7) -> float:
    if confidence is None:
        return default
    return round(max(0.0, min(1.0, confidence / 100.0)), 4)


class ExplainabilityAgent(BaseClinicalAgent):
    """Exports traceable clinical reasoning chains as Flutter graphview DAGs."""

    @property
    def agent_role(self) -> str:
        return "Explainability Specialist"

    @property
    def system_prompt(self) -> str:
        return (
            "You are the MedOracle Explainability Specialist. Summarize grounded multi-agent "
            "findings, contradictions, and recalibrated confidence scores into a transparent "
            "decision-support explanation without claiming a medical diagnosis."
        )

    def build_prompt(self, context: Dict[str, Any]) -> str:
        return (
            "Summarize the following clinical reasoning graph and consensus artifacts into "
            "a clear decision-support narrative:\n"
            f"{context}"
        )

    def export_reasoning_graph(
        self,
        *,
        session_id: Optional[str] = None,
        agent_outputs: Optional[List[Dict[str, Any]]] = None,
        contradiction_result: Optional[Dict[str, Any]] = None,
        debate_transcript: Optional[Dict[str, Any]] = None,
        recalibration_result: Optional[Dict[str, Any]] = None,
        consensus_resolution: Optional[Dict[str, Any]] = None,
    ) -> ReasoningGraphSchema:
        """Build a deterministic, grounded ReasoningGraphSchema from Step 11 & Step 12 outputs."""
        nodes_by_id: Dict[str, GraphNode] = {}
        edges: List[GraphEdge] = []
        seen_edges: set[Tuple[str, str, str]] = set()

        def _add_node(node: GraphNode) -> None:
            if node.id not in nodes_by_id:
                nodes_by_id[node.id] = node

        def _add_edge(edge: GraphEdge) -> None:
            key = (edge.source, edge.target, edge.relation_type)
            if key not in seen_edges and edge.source in nodes_by_id and edge.target in nodes_by_id:
                seen_edges.add(key)
                edges.append(edge)

        specialist_node_ids: List[str] = []
        risk_node_id: Optional[str] = None

        # 1. Specialist agent nodes & grounded evidence nodes (Step 11)
        for idx, raw_out in enumerate(agent_outputs or []):
            if not isinstance(raw_out, dict):
                continue
            role = str(raw_out.get("agent_role") or f"specialist_{idx + 1}")
            node_type = _classify_agent_type(role)
            node_id = f"agent:{_slugify(role)}"
            conf = _clamp_confidence(raw_out.get("confidence"))
            findings = str(raw_out.get("findings") or "").strip()
            _add_node(
                GraphNode(
                    id=node_id,
                    label=role,
                    type=node_type,
                    confidence=conf,
                    agent_role=role,
                    summary=findings[:280] if findings else None,
                    status="completed",
                    metadata={
                        "reasoning_steps": len(raw_out.get("reasoning_chain") or []),
                        "challenge_count": len(raw_out.get("challenges") or []),
                    },
                )
            )
            specialist_node_ids.append(node_id)
            if node_type == "risk":
                risk_node_id = node_id

            for ev_item in raw_out.get("evidence") or []:
                ev_text = str(ev_item).strip()
                if not ev_text:
                    continue
                ev_id = f"evidence:{_slugify(ev_text)}"
                _add_node(
                    GraphNode(
                        id=ev_id,
                        label=ev_text[:80],
                        type="evidence",
                        confidence=None,
                        summary=ev_text,
                        status="grounded",
                    )
                )
                _add_edge(
                    GraphEdge(
                        source=ev_id,
                        target=node_id,
                        weight=1.0,
                        label="evidential_support",
                        relation_type="supports",
                        evidence_references=[ev_text],
                    )
                )

        # Connect data specialists -> risk_prediction node when present
        if risk_node_id:
            for sp_id in specialist_node_ids:
                if sp_id != risk_node_id:
                    sp_conf = nodes_by_id[sp_id].confidence
                    _add_edge(
                        GraphEdge(
                            source=sp_id,
                            target=risk_node_id,
                            weight=_confidence_to_weight(sp_conf),
                            label="informs_risk",
                            relation_type="supports",
                        )
                    )

        # 2. Contradiction nodes & conflict edges (Step 12.1)
        contradictions = (contradiction_result or {}).get("contradictions") or []
        for c_idx, c_item in enumerate(contradictions):
            if not isinstance(c_item, dict):
                continue
            c_id_raw = str(c_item.get("contradiction_id") or f"c_{c_idx + 1}")
            c_node_id = f"contradiction:{_slugify(c_id_raw)}"
            severity = str(c_item.get("severity") or "moderate").lower()
            c_type = str(c_item.get("contradiction_type") or "clinical_conflict")
            c_desc = str(c_item.get("description") or c_item.get("clinical_impact") or c_type)
            _add_node(
                GraphNode(
                    id=c_node_id,
                    label=f"Conflict: {c_type}",
                    type="contradiction",
                    confidence=None,
                    summary=c_desc[:280],
                    status=severity,
                    metadata={"severity": severity},
                )
            )
            c_weight = _SEVERITY_WEIGHT.get(severity, 0.65)
            for agent_key in ("source_agent", "target_agent"):
                a_role = c_item.get(agent_key)
                if a_role:
                    a_id = f"agent:{_slugify(str(a_role))}"
                    if a_id in nodes_by_id:
                        _add_edge(
                            GraphEdge(
                                source=a_id,
                                target=c_node_id,
                                weight=c_weight,
                                label=severity,
                                relation_type="contradicts",
                            )
                        )

        # 3. Recalibrated claims (Step 12.3)
        recalibrated_claims = (recalibration_result or {}).get("recalibrated_claims") or []
        doubt_score = (recalibration_result or {}).get("global_epistemic_doubt_score")
        claim_node_ids: List[str] = []
        for cl_idx, cl in enumerate(recalibrated_claims):
            if not isinstance(cl, dict):
                continue
            claim_id_raw = str(cl.get("claim_id") or f"claim_{cl_idx + 1}")
            cl_node_id = f"claim:{_slugify(claim_id_raw)}"
            final_conf = _clamp_confidence(
                cl.get("final_recalibrated_confidence", cl.get("final_confidence"))
            )
            orig_conf = _clamp_confidence(cl.get("original_confidence"))
            cl_text = str(cl.get("claim_text") or cl.get("claim_summary") or claim_id_raw)
            _add_node(
                GraphNode(
                    id=cl_node_id,
                    label=cl_text[:70],
                    type="claim",
                    confidence=final_conf,
                    agent_role=cl.get("agent_role"),
                    summary=cl_text[:280],
                    status=str(cl.get("calibration_status") or "recalibrated"),
                    metadata={"original_confidence": orig_conf},
                )
            )
            claim_node_ids.append(cl_node_id)
            if cl.get("agent_role"):
                owner_id = f"agent:{_slugify(str(cl['agent_role']))}"
                if owner_id in nodes_by_id:
                    _add_edge(
                        GraphEdge(
                            source=owner_id,
                            target=cl_node_id,
                            weight=_confidence_to_weight(final_conf),
                            label="recalibrated_claim",
                            relation_type="recalibrates",
                        )
                    )

        # 4. Debate rebuttal edges (Step 12.2)
        for rnd in (debate_transcript or {}).get("rounds") or []:
            if not isinstance(rnd, dict):
                continue
            for reb in rnd.get("rebuttals") or []:
                if not isinstance(reb, dict):
                    continue
                resp = reb.get("responding_agent")
                c_id = reb.get("claim_id")
                if resp and c_id:
                    resp_id = f"agent:{_slugify(str(resp))}"
                    target_claim_id = f"claim:{_slugify(str(c_id))}"
                    disp = str(reb.get("disposition") or "defended")
                    _add_edge(
                        GraphEdge(
                            source=resp_id,
                            target=target_claim_id,
                            weight=0.75,
                            label=f"rebuttal ({disp})",
                            relation_type="rebuts",
                            evidence_references=list(reb.get("grounding_evidence") or []),
                        )
                    )

        # 5. Terminal Consensus Verdict node (Step 12.4)
        consensus_id = "consensus:verdict"
        res = consensus_resolution or {}
        consensus_conf = _clamp_confidence(res.get("consensus_confidence"))
        verdict_summary = str(
            res.get("consensus_summary")
            or res.get("summary")
            or "Multi-agent clinical decision-support synthesis."
        )
        verdict_status = str(res.get("resolution_status") or res.get("overall_urgency") or "synthesized")
        _add_node(
            GraphNode(
                id=consensus_id,
                label="Consensus Verdict",
                type="consensus",
                confidence=consensus_conf,
                summary=verdict_summary[:320],
                status=verdict_status,
                metadata={
                    "primary_risk_category": res.get("primary_risk_category"),
                    "overall_urgency": res.get("overall_urgency"),
                    "safety_overrides_applied": bool(res.get("safety_overrides")),
                },
            )
        )

        # Synthesize edges into consensus verdict
        if claim_node_ids:
            for cl_id in claim_node_ids:
                cl_conf = nodes_by_id[cl_id].confidence
                _add_edge(
                    GraphEdge(
                        source=cl_id,
                        target=consensus_id,
                        weight=_confidence_to_weight(cl_conf),
                        label="synthesizes",
                        relation_type="synthesizes",
                    )
                )
        elif risk_node_id:
            _add_edge(
                GraphEdge(
                    source=risk_node_id,
                    target=consensus_id,
                    weight=_confidence_to_weight(nodes_by_id[risk_node_id].confidence),
                    label="synthesizes",
                    relation_type="synthesizes",
                )
            )
        else:
            for sp_id in specialist_node_ids:
                _add_edge(
                    GraphEdge(
                        source=sp_id,
                        target=consensus_id,
                        weight=_confidence_to_weight(nodes_by_id[sp_id].confidence),
                        label="synthesizes",
                        relation_type="synthesizes",
                    )
                )

        # Link unresolved contradictions directly to consensus so UI highlights epistemic caution
        for node in list(nodes_by_id.values()):
            if node.type == "contradiction":
                _add_edge(
                    GraphEdge(
                        source=node.id,
                        target=consensus_id,
                        weight=_SEVERITY_WEIGHT.get(node.status or "moderate", 0.65),
                        label="caution_flag",
                        relation_type="contradicts",
                    )
                )

        narrative = self._build_narrative(
            specialist_count=len(specialist_node_ids),
            contradiction_count=len(contradictions),
            consensus_conf=consensus_conf,
            doubt_score=doubt_score,
            verdict_summary=verdict_summary,
        )

        return ReasoningGraphSchema(
            session_id=session_id,
            root_node_id=consensus_id,
            nodes=list(nodes_by_id.values()),
            edges=edges,
            narrative_summary=narrative,
            epistemic_doubt_score=round(float(doubt_score), 4) if doubt_score is not None else None,
            generated_at=datetime.now(timezone.utc),
            disclaimer=_DISCLAIMER,
        )

    def build_from_graph_state(self, state: Dict[str, Any]) -> ReasoningGraphSchema:
        """Construct ReasoningGraphSchema directly from a LangGraph ClinicalAgentState."""
        outputs: List[Dict[str, Any]] = []
        for key in (
            "symptom_output",
            "medical_history_output",
            "laboratory_output",
            "risk_prediction_output",
        ):
            val = state.get(key)
            if isinstance(val, dict):
                outputs.append(val)
        if not outputs and isinstance(state.get("agent_outputs"), list):
            outputs = [o for o in state["agent_outputs"] if isinstance(o, dict)]

        return self.export_reasoning_graph(
            session_id=state.get("session_id"),
            agent_outputs=outputs,
            contradiction_result=state.get("contradiction_result"),
            debate_transcript=state.get("debate_transcript"),
            recalibration_result=state.get("recalibration_result"),
            consensus_resolution=state.get("consensus_resolution"),
        )

    @staticmethod
    def _build_narrative(
        *,
        specialist_count: int,
        contradiction_count: int,
        consensus_conf: Optional[float],
        doubt_score: Optional[float],
        verdict_summary: str,
    ) -> str:
        conf_str = f"{consensus_conf:.1f}%" if consensus_conf is not None else "N/A"
        doubt_str = f"{float(doubt_score):.2f}" if doubt_score is not None else "N/A"
        return (
            f"Synthesized {specialist_count} specialist assessment(s) and detected "
            f"{contradiction_count} inter-agent contradiction(s). "
            f"Consensus confidence: {conf_str} (epistemic doubt: {doubt_str}). "
            f"Summary: {verdict_summary} [{_DISCLAIMER}]"
        )

