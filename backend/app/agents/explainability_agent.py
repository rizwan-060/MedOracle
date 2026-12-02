"""Explainability Agent & Reasoning Graph Exporter for MedOracle (Step 13.1).

Transforms Step 11 specialist outputs and Step 12 (12.1-12.5) consensus,
debate, recalibration, audit transcript, and persisted event artifacts into a
validated, Flutter `graphview`-compatible directed acyclic graph (`ReasoningGraphSchema`).
"""

from datetime import datetime, timezone
import hashlib
import json
import logging
import math
import re
from typing import Any, Dict, List, Optional, Tuple

from app.agents.base import BaseClinicalAgent
from app.schemas.analysis import (
    REASONING_GRAPH_SCHEMA_VERSION,
    GraphEdge,
    GraphNode,
    ReasoningGraphSchema,
)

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
    return cleaned[:40] or "item"


def _short_hash(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()[:8]


def _classify_evidence_state(ev_text: str) -> Tuple[str, str]:
    """Classify evidence state (present, negative, missing, unavailable, invalid, uncertain) without conflation."""
    lower = ev_text.strip().lower()
    for state in ("missing", "unavailable", "invalid", "uncertain"):
        if f":{state}" in lower or f"({state})" in lower or lower.startswith(f"{state}_") or f" {state}" in lower:
            return state, "derived_from"
    if ":negative" in lower or "(negative)" in lower or lower.startswith("negative_") or " negative" in lower:
        return "negative", "contributes_to"
    return "present", "supports"


def _classify_agent_type(agent_role: str) -> str:
    lower = agent_role.lower()
    for key, node_type in _ROLE_TO_NODE_TYPE.items():
        if key in lower:
            return node_type
    return "claim"


def _clamp_confidence(value: Any) -> Optional[float]:
    """Return confidence in [0, 100], preserving None when unavailable or non-finite."""
    if value is None:
        return None
    try:
        num = float(value)
    except (TypeError, ValueError):
        return None
    if not math.isfinite(num):
        return None
    return round(max(0.0, min(100.0, num)), 2)


def _confidence_to_weight(confidence: Optional[float], default: float = 0.7) -> float:
    """Convert [0, 100] confidence into structural edge weight [0, 1] (never a disease probability)."""
    if confidence is None:
        return default
    return round(max(0.0, min(1.0, confidence / 100.0)), 4)


def compute_source_hash(
    *,
    agent_outputs: Optional[List[Dict[str, Any]]] = None,
    contradiction_result: Optional[Dict[str, Any]] = None,
    debate_transcript: Optional[Dict[str, Any]] = None,
    recalibration_result: Optional[Dict[str, Any]] = None,
    consensus_resolution: Optional[Dict[str, Any]] = None,
    debate_event_refs: Optional[List[Dict[str, Any]]] = None,
    clinical_context: Optional[Dict[str, Any]] = None,
) -> str:
    """Compute a stable SHA-256 provenance digest of all source clinical artifacts."""
    canonical = json.dumps(
        {
            "schema_version": REASONING_GRAPH_SCHEMA_VERSION,
            "agent_outputs": agent_outputs or [],
            "contradiction_result": contradiction_result or {},
            "debate_transcript": debate_transcript or {},
            "recalibration_result": recalibration_result or {},
            "consensus_resolution": consensus_resolution or {},
            "debate_event_refs": debate_event_refs or [],
            "clinical_context": clinical_context or {},
        },
        sort_keys=True,
        separators=(",", ":"),
        default=str,
    )
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()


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
        debate_event_refs: Optional[List[Dict[str, Any]]] = None,
        disease_trajectory: Optional[Dict[str, Any]] = None,
        counterfactuals: Optional[List[Dict[str, Any]]] = None,
        verification_mode: str = "verified_session",
    ) -> ReasoningGraphSchema:
        """Build a deterministic, grounded, cycle-free ReasoningGraphSchema."""
        nodes_by_id: Dict[str, GraphNode] = {}
        edges: List[GraphEdge] = []
        seen_edge_keys: set[Tuple[str, str, str]] = set()
        edge_counter = 0

        def _add_node(node: GraphNode) -> None:
            if node.id not in nodes_by_id:
                nodes_by_id[node.id] = node

        def _add_edge(edge: GraphEdge) -> None:
            nonlocal edge_counter
            key = (edge.source, edge.target, edge.relation_type)
            if (
                key not in seen_edge_keys
                and edge.source != edge.target
                and edge.source in nodes_by_id
                and edge.target in nodes_by_id
            ):
                seen_edge_keys.add(key)
                edge_counter += 1
                if not edge.id:
                    edge.id = f"edge:{edge_counter}:{_slugify(edge.source)}->{_slugify(edge.target)}:{edge.relation_type}"
                edges.append(edge)

        specialist_node_ids: List[str] = []
        unsupported_specialists: List[str] = []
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
            raw_evidence = [str(ev_item).strip() for ev_item in (raw_out.get("evidence") or []) if str(ev_item).strip()]
            has_grounded_evidence = any(_classify_evidence_state(ev)[0] in ("present", "negative") for ev in raw_evidence)
            if node_type != "risk" and not has_grounded_evidence:
                unsupported_specialists.append(node_id)

            _add_node(
                GraphNode(
                    id=node_id,
                    label=role,
                    type=node_type,
                    confidence=conf,
                    confidence_source="specialist_agent" if conf is not None else "unavailable",
                    agent_role=role,
                    summary=findings[:280] if findings else None,
                    status="completed" if (node_type == "risk" or has_grounded_evidence) else "unsupported_no_evidence",
                    provenance={
                        "source_type": "specialist_output",
                        "agent_role": role,
                        "evidence_backed": has_grounded_evidence,
                    },
                    metadata={
                        "reasoning_steps": len(raw_out.get("reasoning_chain") or []),
                        "challenge_count": len(raw_out.get("challenges") or []),
                    },
                )
            )
            specialist_node_ids.append(node_id)
            if node_type == "risk":
                risk_node_id = node_id

            for ev_text in raw_evidence:
                ev_state, ev_rel = _classify_evidence_state(ev_text)
                ev_id = f"evidence:{_slugify(ev_text)}_{_short_hash(ev_text)}"
                _add_node(
                    GraphNode(
                        id=ev_id,
                        label=ev_text[:80],
                        type="evidence",
                        confidence=None,
                        confidence_source="not_applicable",
                        summary=ev_text,
                        status=ev_state,
                        provenance={
                            "source_type": "patient_evidence",
                            "evidence_key": ev_text,
                            "evidence_state": ev_state,
                            "excludes_disease": False,
                        },
                    )
                )
                _add_edge(
                    GraphEdge(
                        source=ev_id,
                        target=node_id,
                        weight=1.0 if ev_state == "present" else (0.75 if ev_state == "negative" else 0.25),
                        label=f"evidence_{ev_state}",
                        relation_type=ev_rel,
                        evidence_references=[ev_text],
                        derivation_rule=f"specialist_cited_evidence_{ev_state}",
                    )
                )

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
                            relation_type="contributes_to",
                            derivation_rule="langgraph_fan_in_to_risk_prediction",
                        )
                    )

        # 2. Contradiction nodes & conflict edges (Step 12.1: supports both 'issues' and 'contradictions')
        contradictions = (
            (contradiction_result or {}).get("issues")
            or (contradiction_result or {}).get("contradictions")
            or []
        )
        for c_idx, c_item in enumerate(contradictions):
            if not isinstance(c_item, dict):
                continue
            c_id_raw = str(c_item.get("issue_id") or c_item.get("contradiction_id") or f"c_{c_idx + 1}")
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
                    confidence_source="not_applicable",
                    summary=c_desc[:280],
                    status=str(c_item.get("clinical_status") or severity),
                    provenance={
                        "source_type": "contradiction_detector",
                        "issue_id": c_id_raw,
                        "evidence_references": list(c_item.get("evidence_references") or []),
                    },
                    metadata={"severity": severity},
                )
            )
            c_weight = _SEVERITY_WEIGHT.get(severity, 0.65)
            involved_agents: List[str] = list(c_item.get("conflicting_agents") or [])
            for legacy_key in ("source_agent", "target_agent"):
                if c_item.get(legacy_key):
                    involved_agents.append(str(c_item[legacy_key]))
            for a_role in involved_agents:
                a_id = f"agent:{_slugify(str(a_role))}"
                if a_id in nodes_by_id:
                    _add_edge(
                        GraphEdge(
                            source=a_id,
                            target=c_node_id,
                            weight=c_weight,
                            label=severity,
                            relation_type="contradicts",
                            evidence_references=list(c_item.get("evidence_references") or []),
                            derivation_rule="contradiction_detector_pair",
                        )
                    )

        # 3. Recalibrated claims (Step 12.3)
        recalibrated_claims = (recalibration_result or {}).get("recalibrated_claims") or []
        res = consensus_resolution or {}
        doubt_score = (
            (recalibration_result or {}).get("global_epistemic_doubt_score")
            if (recalibration_result or {}).get("global_epistemic_doubt_score") is not None
            else res.get("global_epistemic_doubt_score")
        )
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
                    confidence_source="recalibration_engine" if final_conf is not None else "unavailable",
                    agent_role=cl.get("agent_role"),
                    summary=cl_text[:280],
                    status=str(cl.get("calibration_status") or "recalibrated"),
                    provenance={"source_type": "recalibration_claim", "claim_id": claim_id_raw},
                    metadata={"original_confidence": orig_conf},
                )
            )
            claim_node_ids.append(cl_node_id)
            if cl.get("agent_role"):
                raw_role = str(cl["agent_role"])
                owner_id = f"agent:{_slugify(raw_role)}"
                if owner_id not in nodes_by_id:
                    target_type = _classify_agent_type(raw_role)
                    owner_id = next(
                        (nid for nid in specialist_node_ids if nodes_by_id[nid].type == target_type),
                        owner_id,
                    )
                if owner_id in nodes_by_id:
                    _add_edge(
                        GraphEdge(
                            source=owner_id,
                            target=cl_node_id,
                            weight=_confidence_to_weight(final_conf),
                            label="recalibrated_claim",
                            relation_type="derived_from",
                            derivation_rule="agent_claim_recalibration",
                        )
                    )

        # 4. Debate rebuttal edges (Step 12.2: supports both flat 'rebuttals' and 'rounds[*].rebuttals')
        transcript = debate_transcript or {}
        flat_rebuttals: List[Dict[str, Any]] = list(transcript.get("rebuttals") or [])
        for rnd in transcript.get("rounds") or []:
            if isinstance(rnd, dict):
                flat_rebuttals.extend(rnd.get("rebuttals") or [])
        for reb in flat_rebuttals:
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
                        derivation_rule="adversarial_debate_rebuttal",
                    )
                )

        # 5. Step 12.4 Claim Resolutions, Minority Opinions, Safety Warnings & Audit Transcript
        audit_tr = res.get("audit_transcript") if isinstance(res.get("audit_transcript"), dict) else {}
        claim_resolutions = res.get("claim_resolutions") or audit_tr.get("claim_resolutions") or []
        minority_node_ids: List[str] = []
        for cr_idx, cr in enumerate(claim_resolutions):
            if not isinstance(cr, dict):
                continue
            cr_claim_id = str(cr.get("claim_id") or f"resolved_{cr_idx + 1}")
            outcome_val = str(cr.get("resolution_outcome") or cr.get("disposition") or "resolved")
            if "minority" in outcome_val.lower() or cr.get("minority_opinion_preserved") or cr.get("is_minority_opinion"):
                min_id = f"minority:{_slugify(cr_claim_id)}"
                min_conf = _clamp_confidence(cr.get("final_confidence"))
                min_text = str(cr.get("claim_text") or cr.get("dissent_rationale") or cr_claim_id)
                _add_node(
                    GraphNode(
                        id=min_id,
                        label=f"Minority Opinion: {min_text[:55]}",
                        type="minority_opinion",
                        confidence=min_conf,
                        confidence_source="consensus_resolver" if min_conf is not None else "unavailable",
                        agent_role=cr.get("agent_role"),
                        summary=min_text[:280],
                        status="preserved",
                        provenance={"source_type": "consensus_minority_opinion", "claim_id": cr_claim_id},
                    )
                )
                minority_node_ids.append(min_id)

        safety_warnings = res.get("clinical_safety_warnings") or audit_tr.get("clinical_safety_warnings") or []
        safety_node_ids: List[str] = []
        for sw_idx, sw in enumerate(safety_warnings):
            if not isinstance(sw, dict):
                continue
            sw_id_raw = str(sw.get("warning_id") or sw.get("rule_id") or f"sw_{sw_idx + 1}")
            sw_node_id = f"safety:{_slugify(sw_id_raw)}"
            sw_msg = str(sw.get("message") or sw.get("rationale") or sw.get("title") or sw_id_raw)
            _add_node(
                GraphNode(
                    id=sw_node_id,
                    label=f"Safety Override: {sw_id_raw}",
                    type="safety_warning",
                    confidence=None,
                    confidence_source="deterministic_rule",
                    summary=sw_msg[:280],
                    status=str(sw.get("severity") or "critical"),
                    provenance={"source_type": "safety_override_warning", "warning_id": sw_id_raw},
                )
            )
            safety_node_ids.append(sw_node_id)

        # 6. Terminal Consensus Verdict node (Step 12.4)
        consensus_id = "consensus:verdict"
        consensus_conf = _clamp_confidence(res.get("consensus_confidence"))
        if consensus_conf is None and claim_node_ids:
            confs = [nodes_by_id[cid].confidence for cid in claim_node_ids if nodes_by_id[cid].confidence is not None]
            if confs:
                consensus_conf = round(sum(confs) / len(confs), 2)
                conf_source = "mean_recalibrated_claims"
            else:
                conf_source = "unavailable"
        else:
            conf_source = "consensus_resolver" if consensus_conf is not None else "unavailable"

        verdict_summary = str(
            res.get("resolution_summary")
            or res.get("consensus_summary")
            or res.get("summary")
            or "Multi-agent clinical decision-support synthesis."
        )
        verdict_status = str(res.get("overall_outcome") or res.get("overall_urgency") or "synthesized")
        event_refs = [
            {
                "event_id": str(ev.get("event_id", "")),
                "sequence_number": ev.get("sequence_number"),
                "event_type": str(ev.get("event_type", "")),
            }
            for ev in (debate_event_refs or [])
            if isinstance(ev, dict) and ev.get("event_id")
        ]
        traj = disease_trajectory or {}
        _add_node(
            GraphNode(
                id=consensus_id,
                label="Consensus Verdict",
                type="consensus",
                confidence=consensus_conf,
                confidence_source=conf_source,
                summary=verdict_summary[:320],
                status=verdict_status,
                provenance={
                    "source_type": "consensus_resolution",
                    "verification_mode": verification_mode,
                    "transcript_id": audit_tr.get("transcript_id"),
                    "canonical_transcript_hash": audit_tr.get("canonical_transcript_hash"),
                    "debate_event_count": len(event_refs),
                    "unsupported_specialist_count": len(unsupported_specialists),
                    "trajectory_forecast_id": traj.get("forecast_id"),
                    "trajectory_direction": traj.get("overall_direction"),
                    "counterfactual_scenario_ids": [
                        cf.get("scenario_id") for cf in (counterfactuals or []) if isinstance(cf, dict) and cf.get("scenario_id")
                    ],
                },
                metadata={
                    "overall_outcome": res.get("overall_outcome"),
                    "primary_diagnoses": list(res.get("primary_diagnoses") or []),
                    "differential_diagnoses": list(res.get("differential_diagnoses") or []),
                    "safety_critical_diagnoses": list(res.get("safety_critical_diagnoses") or []),
                    "safety_warnings_count": len(safety_warnings),
                },
            )
        )

        # Synthesize edges into consensus verdict
        for cl_id in claim_node_ids:
            _add_edge(
                GraphEdge(
                    source=cl_id,
                    target=consensus_id,
                    weight=_confidence_to_weight(nodes_by_id[cl_id].confidence),
                    label="synthesizes",
                    relation_type="synthesizes",
                    derivation_rule="recalibrated_claim_to_consensus",
                )
            )
        if risk_node_id:
            _add_edge(
                GraphEdge(
                    source=risk_node_id,
                    target=consensus_id,
                    weight=_confidence_to_weight(nodes_by_id[risk_node_id].confidence),
                    label="synthesizes",
                    relation_type="synthesizes",
                    derivation_rule="risk_agent_to_consensus",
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
                        derivation_rule="specialist_to_consensus",
                    )
                )

        for node in list(nodes_by_id.values()):
            if node.type == "contradiction":
                _add_edge(
                    GraphEdge(
                        source=node.id,
                        target=consensus_id,
                        weight=_SEVERITY_WEIGHT.get(node.metadata.get("severity", "moderate"), 0.65),
                        label="caution_flag",
                        relation_type="contradicts",
                        derivation_rule="unresolved_contradiction_caution",
                    )
                )
        for min_id in minority_node_ids:
            _add_edge(
                GraphEdge(
                    source=min_id,
                    target=consensus_id,
                    weight=_confidence_to_weight(nodes_by_id[min_id].confidence, default=0.5),
                    label="minority_dissent",
                    relation_type="contributes_to",
                    derivation_rule="minority_opinion_preservation",
                )
            )
        for sw_id in safety_node_ids:
            _add_edge(
                GraphEdge(
                    source=sw_id,
                    target=consensus_id,
                    weight=0.95,
                    label="safety_override",
                    relation_type="contributes_to",
                    derivation_rule="deterministic_safety_override",
                )
            )

        src_hash = compute_source_hash(
            agent_outputs=agent_outputs,
            contradiction_result=contradiction_result,
            debate_transcript=debate_transcript,
            recalibration_result=recalibration_result,
            consensus_resolution=consensus_resolution,
            debate_event_refs=event_refs,
        )
        graph_status = "complete" if (specialist_node_ids and res and not unsupported_specialists) else "partial"
        narrative = self._build_narrative(
            specialist_count=len(specialist_node_ids),
            contradiction_count=len(contradictions),
            consensus_conf=consensus_conf,
            doubt_score=doubt_score,
            verdict_summary=verdict_summary,
        )

        return ReasoningGraphSchema(
            schema_version=REASONING_GRAPH_SCHEMA_VERSION,
            graph_status=graph_status,
            session_id=session_id,
            source_hash=src_hash,
            root_node_id=consensus_id,
            nodes=list(nodes_by_id.values()),
            edges=edges,
            debate_event_refs=event_refs,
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
            disease_trajectory=state.get("disease_trajectory"),
            counterfactuals=state.get("counterfactuals"),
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
        conf_str = f"{consensus_conf:.1f}%" if consensus_conf is not None else "Unavailable"
        doubt_str = f"{float(doubt_score):.2f}" if doubt_score is not None else "Unavailable"
        return (
            f"Synthesized {specialist_count} specialist assessment(s) and detected "
            f"{contradiction_count} inter-agent contradiction(s). "
            f"Consensus confidence: {conf_str} (epistemic doubt: {doubt_str}). "
            f"Summary: {verdict_summary} [{_DISCLAIMER}]"
        )
