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
    assert {"supports", "contradicts", "rebuts", "recalibrates", "synthesizes"}.issubset(relation_types)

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
    assert final_state["current_phase"] == "consensus_resolution_completed"
    rg = final_state.get("reasoning_graph")
    assert isinstance(rg, dict)
    assert rg["root_node_id"] == "consensus:verdict"
    assert len(rg["nodes"]) > 0
    assert len(rg["edges"]) > 0

