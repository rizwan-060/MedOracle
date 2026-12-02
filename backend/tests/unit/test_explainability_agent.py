"""Unit tests for Step 13.1 — ExplainabilityAgent & Reasoning Graph Exporter."""

from app.agents.explainability_agent import ExplainabilityAgent
from app.graph import create_initial_graph_state, run_clinical_graph
from app.schemas.analysis import ReasoningGraphSchema


def test_explainability_agent_exports_full_flutter_graphview_dag():
    """Verify full Step 11 + Step 12 artifacts map into grounded nodes, edges, weights, and narrative."""
    agent = ExplainabilityAgent()
    graph = agent.export_reasoning_graph(
        session_id="sess-exp-1",
        agent_outputs=[
            {
                "agent_role": "Symptom Specialist",
                "findings": "Exertional chest tightness and dyspnea.",
                "confidence": 82.0,
                "reasoning_chain": ["Chest pain on exertion"],
                "evidence": ["chest_pain", "dyspnea"],
                "challenges": [],
            },
            {
                "agent_role": "Laboratory Specialist",
                "findings": "Borderline hs-troponin I.",
                "confidence": 74.0,
                "reasoning_chain": ["Troponin at 0.018 ng/mL"],
                "evidence": ["hs_troponin_i_ng_ml:0.018"],
                "challenges": ["Serial troponin needed"],
            },
            {
                "agent_role": "Risk Prediction Specialist",
                "findings": "Elevated 10-year cardiovascular risk.",
                "confidence": 85.0,
                "reasoning_chain": ["Framingham 18.5%"],
                "evidence": ["framingham_18_5"],
                "challenges": [],
            },
        ],
        contradiction_result={
            "contradictions": [
                {
                    "contradiction_id": "c-troponin-1",
                    "contradiction_type": "biomarker_symptom_discordance",
                    "severity": "high",
                    "source_agent": "Symptom Specialist",
                    "target_agent": "Laboratory Specialist",
                    "description": "Single normal/borderline troponin does not exclude ACS.",
                }
            ]
        },
        recalibration_result={
            "global_epistemic_doubt_score": 0.28,
            "recalibrated_claims": [
                {
                    "claim_id": "claim_acs_risk",
                    "agent_role": "Risk Prediction Specialist",
                    "claim_text": "High cardiovascular risk requiring serial troponin.",
                    "original_confidence": 85.0,
                    "final_recalibrated_confidence": 79.5,
                    "calibration_status": "recalibrated",
                }
            ],
        },
        debate_transcript={
            "rounds": [
                {
                    "round_number": 1,
                    "rebuttals": [
                        {
                            "responding_agent": "Laboratory Specialist",
                            "claim_id": "claim_acs_risk",
                            "disposition": "revised",
                            "grounding_evidence": ["hs_troponin_i_ng_ml:0.018"],
                        }
                    ],
                }
            ]
        },
        consensus_resolution={
            "primary_risk_category": "cardiovascular",
            "overall_urgency": "high",
            "consensus_confidence": 79.5,
            "consensus_summary": "Cardiovascular risk elevated; serial ECG/troponin evaluation recommended.",
        },
    )

    assert isinstance(graph, ReasoningGraphSchema)
    assert graph.session_id == "sess-exp-1"
    assert graph.root_node_id == "consensus:verdict"
    assert graph.epistemic_doubt_score == 0.28
    assert "does not provide clinical diagnosis" in graph.disclaimer

    node_types = {n.type for n in graph.nodes}
    assert {"symptom", "lab", "risk", "evidence", "contradiction", "claim", "consensus"}.issubset(node_types)

    relation_types = {e.relation_type for e in graph.edges}
    assert {"supports", "contradicts", "rebuts", "derived_from", "contributes_to", "synthesizes"}.issubset(relation_types)

    node_ids = {n.id for n in graph.nodes}
    for edge in graph.edges:
        assert edge.source in node_ids
        assert edge.target in node_ids
        if edge.weight is not None:
            assert 0.0 <= edge.weight <= 1.0


def test_explainability_agent_handles_minimal_or_missing_artifacts():
    """Ensure missing contradictions, history, or recalibration still yields a valid graph."""
    agent = ExplainabilityAgent()
    graph = agent.export_reasoning_graph(
        session_id="sess-min-1",
        agent_outputs=[
            {
                "agent_role": "Symptom Specialist",
                "findings": "Mild fatigue.",
                "confidence": 60.0,
                "evidence": ["fatigue"],
            }
        ],
    )
    assert graph.root_node_id == "consensus:verdict"
    assert len(graph.nodes) >= 3  # evidence + symptom + consensus
    assert any(e.target == "consensus:verdict" and e.relation_type == "synthesizes" for e in graph.edges)


def test_langgraph_pipeline_populates_reasoning_graph_without_breaking_phase():
    """Verify full LangGraph workflow populates reasoning_graph and keeps consensus_resolution_completed."""
    state = create_initial_graph_state(
        session_id="sess-lg-exp-1",
        patient_demographics={"age": 54, "sex": "male"},
        symptoms_data={"symptoms": ["chest_pain"], "severity": 7},
        laboratory_data={"systolic_bp": 148.0, "hba1c_percent": 6.4},
        clinical_scores={"framingham_risk_percent": 19.0},
        ml_predictions={"cardiovascular_risk_percent": 22.0},
        provider="mock",
        use_cache=False,
    )
    final_state = run_clinical_graph(state)
    assert final_state["current_phase"] in ("consensus_resolution_completed", "trajectory_forecasting_completed")
    rg = final_state.get("reasoning_graph")
    assert isinstance(rg, dict)
    assert rg["root_node_id"] == "consensus:verdict"
    assert len(rg["nodes"]) > 0
    assert len(rg["edges"]) > 0


def test_reasoning_graph_rejects_dangling_duplicates_cycles_and_bad_versions():
    """Prove DAG invariants: reject dangling edges, duplicate IDs, cycles, self-loops, and bad versions."""
    import pytest
    from pydantic import ValidationError
    from app.schemas.analysis import GraphEdge, GraphNode

    n1 = GraphNode(id="n1", label="N1", type="symptom")
    n2 = GraphNode(id="n2", label="N2", type="consensus")

    # Duplicate node ID
    with pytest.raises(ValidationError):
        ReasoningGraphSchema(nodes=[n1, n1], edges=[])

    # Dangling edge
    with pytest.raises(ValidationError):
        ReasoningGraphSchema(nodes=[n1], edges=[GraphEdge(source="n1", target="missing")])

    # Self-loop
    with pytest.raises(ValidationError):
        ReasoningGraphSchema(nodes=[n1], edges=[GraphEdge(source="n1", target="n1")])

    # Cycle n1 -> n2 -> n1
    with pytest.raises(ValidationError):
        ReasoningGraphSchema(
            nodes=[n1, n2],
            edges=[
                GraphEdge(id="e1", source="n1", target="n2"),
                GraphEdge(id="e2", source="n2", target="n1"),
            ],
        )

    # Duplicate edge ID
    with pytest.raises(ValidationError):
        ReasoningGraphSchema(
            nodes=[n1, n2],
            edges=[
                GraphEdge(id="dup", source="n1", target="n2"),
                GraphEdge(id="dup", source="n1", target="n2", relation_type="contributes_to"),
            ],
        )

    # Invalid root_node_id
    with pytest.raises(ValidationError):
        ReasoningGraphSchema(root_node_id="not_in_nodes", nodes=[n1], edges=[])

    # Incompatible schema_version
    with pytest.raises(ValidationError):
        ReasoningGraphSchema(schema_version="2.0.0", nodes=[n1], edges=[])


def test_explainability_preserves_missing_confidence_minority_and_safety_warnings():
    """Ensure missing confidence stays None (never 0.0), and minority/safety nodes are preserved."""
    agent = ExplainabilityAgent()
    graph = agent.export_reasoning_graph(
        session_id="sess-uncert-1",
        agent_outputs=[
            {
                "agent_role": "Medical History Specialist",
                "findings": "History unavailable.",
                "confidence": None,
                "evidence": [],
            }
        ],
        consensus_resolution={
            "overall_outcome": "partial_consensus",
            "resolution_summary": "Partial consensus with preserved minority dissent and safety override.",
            "global_epistemic_doubt_score": 0.42,
            "claim_resolutions": [
                {
                    "claim_id": "cl_min_1",
                    "agent_role": "Symptom Specialist",
                    "claim_text": "Consider unstable angina despite initial normal troponin.",
                    "resolution_outcome": "minority_opinion_preserved",
                    "final_confidence": 68.0,
                }
            ],
            "clinical_safety_warnings": [
                {
                    "warning_id": "ACS_SERIAL_TROPONIN",
                    "severity": "critical",
                    "message": "Serial troponin required before ACS rule-out.",
                }
            ],
            "audit_transcript": {
                "transcript_id": "tr-1",
                "canonical_transcript_hash": "abc123",
            },
        },
        debate_event_refs=[{"event_id": "ev-1", "sequence_number": 1, "event_type": "debate_started"}],
    )

    hist_node = next(n for n in graph.nodes if n.type == "history")
    assert hist_node.confidence is None
    assert hist_node.confidence_source == "unavailable"
    assert any(n.type == "minority_opinion" for n in graph.nodes)
    assert any(n.type == "safety_warning" for n in graph.nodes)
    cons_node = next(n for n in graph.nodes if n.id == "consensus:verdict")
    assert cons_node.provenance["transcript_id"] == "tr-1"
    assert cons_node.provenance["debate_event_count"] == 1
    assert len(graph.debate_event_refs) == 1


def test_explainability_node_failure_isolation_and_specialist_only_path(monkeypatch):
    """Verify explainability_node failure does not crash clinical verdict and include_consensus=False works."""
    from app.graph import nodes as graph_nodes
    from app.agents import explainability_agent as exp_mod

    state_no_cons = create_initial_graph_state(
        session_id="sess-nocons-1",
        patient_demographics={"age": 45, "sex": "female"},
        symptoms_data={"symptoms": ["fatigue"], "severity": 3},
        provider="mock",
        use_cache=False,
    )
    res_no_cons = run_clinical_graph(state_no_cons, include_consensus=False)
    assert res_no_cons["current_phase"] == "risk_prediction_completed"
    assert res_no_cons["reasoning_graph"] is None

    def _boom(self, state):
        raise RuntimeError("simulated graph failure")

    monkeypatch.setattr(exp_mod.ExplainabilityAgent, "build_from_graph_state", _boom)
    out = graph_nodes.explainability_node({"session_id": "sess-err-1"})
    assert out["reasoning_graph"]["graph_status"] == "failed"
    assert out["reasoning_graph"]["nodes"] == []
    assert "Explainability graph export failed" in out["warnings"][0]


def test_graph_connectivity_non_finite_types_and_collision_resistance():
    """Verify disconnected components, invalid types, non-finite floats, and long-label hash resistance."""
    import math
    import pytest
    from pydantic import ValidationError
    from app.agents.explainability_agent import compute_source_hash
    from app.schemas.analysis import GraphEdge, GraphNode

    n1 = GraphNode(id="n1", label="N1", type="symptom")
    orphan = GraphNode(id="orphan", label="Orphan", type="lab")
    root = GraphNode(id="consensus:verdict", label="Verdict", type="consensus")

    # Disconnected orphan rejected in complete graph
    with pytest.raises(ValidationError):
        ReasoningGraphSchema(
            graph_status="complete",
            root_node_id="consensus:verdict",
            nodes=[n1, orphan, root],
            edges=[GraphEdge(source="n1", target="consensus:verdict")],
        )

    # Terminal root outgoing edge rejected in complete graph
    with pytest.raises(ValidationError):
        ReasoningGraphSchema(
            graph_status="complete",
            root_node_id="consensus:verdict",
            nodes=[n1, root],
            edges=[GraphEdge(source="consensus:verdict", target="n1")],
        )

    # Unsupported node type and relation type rejected
    with pytest.raises(ValidationError):
        GraphNode(id="bad", label="Bad", type="unknown_type")
    with pytest.raises(ValidationError):
        GraphEdge(source="n1", target="consensus:verdict", relation_type="fabricated_rel")

    # Non-finite values rejected
    for bad_num in (math.nan, math.inf, -math.inf):
        with pytest.raises(ValidationError):
            GraphNode(id="nf", label="NF", type="symptom", confidence=bad_num)
        with pytest.raises(ValidationError):
            GraphEdge(source="n1", target="consensus:verdict", weight=bad_num)
        with pytest.raises(ValidationError):
            ReasoningGraphSchema(
                graph_status="partial",
                nodes=[n1],
                edges=[],
                epistemic_doubt_score=bad_num,
            )

    # Long similar evidence strings do not collide and missing vs negative states remain distinct
    agent = ExplainabilityAgent()
    prefix = "high_sensitivity_troponin_i_serial_measurement_at_hour_"
    graph = agent.export_reasoning_graph(
        session_id="sess-ev-states",
        agent_outputs=[
            {
                "agent_role": "Laboratory Specialist",
                "findings": "Troponin missing at 3h; ECG negative.",
                "confidence": 70.0,
                "evidence": [
                    f"{prefix}0:present",
                    f"{prefix}3:missing",
                    "ecg_st_elevation:negative",
                ],
            }
        ],
    )
    ev_nodes = {n.summary: n for n in graph.nodes if n.type == "evidence"}
    assert len(ev_nodes) == 3
    assert ev_nodes[f"{prefix}3:missing"].status == "missing"
    assert ev_nodes["ecg_st_elevation:negative"].status == "negative"
    missing_edge = next(e for e in graph.edges if e.source == ev_nodes[f"{prefix}3:missing"].id)
    assert missing_edge.relation_type == "derived_from"

    # Source hash determinism & invalidation
    h1 = compute_source_hash(agent_outputs=[{"agent_role": "Symptom", "confidence": 80.0}])
    h2 = compute_source_hash(agent_outputs=[{"confidence": 80.0, "agent_role": "Symptom"}])
    h3 = compute_source_hash(agent_outputs=[{"agent_role": "Symptom", "confidence": 81.0}])
    assert h1 == h2
    assert h1 != h3
    assert h1 != "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"


def test_unsupported_specialist_marks_partial_and_negative_evidence_semantics():
    """Verify unsupported conclusions yield partial graph, negative evidence is distinct, and debug text is blocked."""
    import pytest
    from pydantic import ValidationError
    from app.schemas.analysis import ExplainabilityExportRequest

    agent = ExplainabilityAgent()
    graph = agent.export_reasoning_graph(
        session_id="sess-gap-23",
        agent_outputs=[
            {
                "agent_role": "Symptom Specialist",
                "findings": "Chest pain reported without cited evidence.",
                "confidence": 75.0,
                "evidence": [],
            },
            {
                "agent_role": "Laboratory Specialist",
                "findings": "Initial troponin negative; missing 3h repeat.",
                "confidence": 65.0,
                "evidence": ["troponin_i:negative", "troponin_3h:missing"],
            },
        ],
        consensus_resolution={
            "overall_outcome": "partial_consensus",
            "resolution_summary": "Serial testing needed.",
        },
        verification_mode="client_supplied_unverified",
    )

    assert graph.graph_status == "partial"
    sym_node = next(n for n in graph.nodes if n.type == "symptom")
    assert sym_node.status == "unsupported_no_evidence"
    assert sym_node.provenance["evidence_backed"] is False

    neg_node = next(n for n in graph.nodes if n.summary == "troponin_i:negative")
    assert neg_node.provenance["excludes_disease"] is False
    neg_edge = next(e for e in graph.edges if e.source == neg_node.id)
    assert neg_edge.relation_type == "contributes_to"
    assert neg_edge.relation_type != "supports"

    miss_node = next(n for n in graph.nodes if n.summary == "troponin_3h:missing")
    miss_edge = next(e for e in graph.edges if e.source == miss_node.id)
    assert miss_edge.relation_type == "derived_from"
    assert miss_edge.relation_type != "supports"

    # PII & raw clinical note keys rejected on POST
    with pytest.raises(ValidationError):
        ExplainabilityExportRequest(
            session_id="sess-pii",
            agent_outputs=[
                {
                    "agent_role": "Symptom Specialist",
                    "findings": "Chest pain",
                    "metadata": {"patient_name": "John Doe", "raw_clinical_notes": "Full chart"},
                }
            ],
        )

    cons_node = next(n for n in graph.nodes if n.id == "consensus:verdict")
    assert cons_node.provenance["verification_mode"] == "client_supplied_unverified"
    assert cons_node.provenance["unsupported_specialist_count"] == 1

    # Embedded traceback/prompt text rejected on POST
    with pytest.raises(ValidationError):
        ExplainabilityExportRequest(
            session_id="sess-leak",
            agent_outputs=[
                {
                    "agent_role": "Symptom Specialist",
                    "findings": "Traceback (most recent call last): leaked stack",
                }
            ],
        )

