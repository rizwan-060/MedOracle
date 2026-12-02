"""Unit tests for Step 13.3 — Counterfactual Lifestyle Simulator & LangGraph Integration."""

from app.agents.counterfactual_agent import CounterfactualAgent
from app.graph import create_initial_graph_state, nodes as graph_nodes, run_clinical_graph
from app.schemas.counterfactual import InterventionSpec


def test_counterfactual_single_and_combined_interventions_with_diminishing_returns():
    """Verify single vs combined lifestyle interventions reuse Step 13.2 baseline and apply sub-additive bounds."""
    agent = CounterfactualAgent()
    single = agent.simulate_scenarios(
        patient_id="pat-cf-1",
        current_risk_percent=28.0,
        interventions=[
            InterventionSpec(intervention_type="physical_activity", parameters={"target_minutes_per_week": 150})
        ],
    )
    assert single.status == "completed"
    assert single.baseline_forecast_id is not None
    assert len(single.horizon_comparisons) == 3
    for comp in single.horizon_comparisons:
        assert comp.delta_risk_percent == round(comp.counterfactual_risk_percent - comp.baseline_risk_percent, 2)
        assert comp.counterfactual_risk_percent < comp.baseline_risk_percent
        assert comp.counterfactual_upper_percent >= comp.counterfactual_risk_percent
        assert comp.counterfactual_lower_percent <= comp.counterfactual_risk_percent

    combined = agent.simulate_scenarios(
        patient_id="pat-cf-1",
        current_risk_percent=28.0,
        medical_history_data={"smoking_status": "current"},
        interventions=[
            InterventionSpec(intervention_type="physical_activity", parameters={"target_minutes_per_week": 150}),
            InterventionSpec(intervention_type="smoking_cessation", parameters={"target_status": "quit"}),
            InterventionSpec(intervention_type="dietary_modification", parameters={"diet_pattern": "mediterranean"}),
            InterventionSpec(intervention_type="sleep_consistency", parameters={"target_hours_per_night": 8.0}),
        ],
    )
    assert combined.status == "completed"
    assert any("diminishing-returns" in a for a in combined.assumptions)
    assert combined.horizon_comparisons[-1].delta_risk_percent < single.horizon_comparisons[-1].delta_risk_percent
    assert combined.horizon_comparisons[-1].counterfactual_risk_percent >= 1.0


def test_counterfactual_rejects_unsupported_or_invalid_without_fabricating():
    """Unsupported or invalid interventions must never invent clinical coefficients."""
    agent = CounterfactualAgent()
    res_unsup = agent.simulate_scenarios(
        patient_id="pat-cf-2",
        current_risk_percent=20.0,
        interventions=[InterventionSpec(intervention_type="unproven_miracle_herb", parameters={})],
    )
    assert res_unsup.status == "unsupported"
    assert res_unsup.horizon_comparisons == []
    assert res_unsup.interventions_evaluated[0].supported is False

    res_partial = agent.simulate_scenarios(
        patient_id="pat-cf-2",
        current_risk_percent=20.0,
        interventions=[
            InterventionSpec(intervention_type="physical_activity", parameters={"target_minutes_per_week": 150}),
            InterventionSpec(intervention_type="extreme_fasting", parameters={}),
        ],
    )
    assert res_partial.status == "partial_unsupported"
    assert len(res_partial.horizon_comparisons) == 3

    res_bad_range = agent.simulate_scenarios(
        patient_id="pat-cf-2",
        current_risk_percent=20.0,
        interventions=[InterventionSpec(intervention_type="sleep_consistency", parameters={"target_hours_per_night": 2.0})],
    )
    assert res_bad_range.status == "unsupported"
    assert res_bad_range.interventions_evaluated[0].status == "invalid"


def test_counterfactual_abstains_on_insufficient_baseline_and_preserves_safety_warnings():
    """Missing baseline data abstains; sparse/contradictory consensus preserves safety warnings and doubt."""
    agent = CounterfactualAgent()
    abstain = agent.simulate_scenarios(
        patient_id="pat-empty",
        interventions=[InterventionSpec(intervention_type="physical_activity", parameters={"target_minutes_per_week": 150})],
    )
    assert abstain.status == "insufficient_baseline_data"
    assert abstain.horizon_comparisons == []

    safety_res = agent.simulate_scenarios(
        patient_id="pat-warn",
        current_risk_percent=35.0,
        epistemic_doubt_score=0.55,
        consensus_resolution={
            "overall_outcome": "unresolved_consensus",
            "clinical_safety_warnings": [{"warning_id": "ACS_ALERT", "message": "Immediate ECG required."}],
        },
        interventions=[InterventionSpec(intervention_type="dietary_modification", parameters={"diet_pattern": "dash"})],
    )
    assert len(safety_res.preserved_safety_warnings) == 1
    assert safety_res.epistemic_doubt_score == 0.55
    assert "do NOT guarantee disease prevention" in safety_res.disclaimer


def test_langgraph_counterfactual_integration_and_failure_isolation(monkeypatch):
    """Verify LangGraph populates counterfactuals + explainability provenance and isolates node failures."""
    state = create_initial_graph_state(
        session_id="sess-lg-cf-1",
        patient_demographics={"age": 55, "sex": "male"},
        symptoms_data={"symptoms": ["chest_pain"], "severity": 6},
        laboratory_data={"systolic_bp": 146.0, "hba1c_percent": 6.3},
        clinical_scores={"framingham_risk_percent": 20.0},
        ml_predictions={"cardiovascular_risk_percent": 23.0},
        provider="mock",
        use_cache=False,
    )
    final_state = run_clinical_graph(state)
    cfs = final_state.get("counterfactuals")
    assert isinstance(cfs, list) and len(cfs) == 1
    assert cfs[0]["status"] == "completed"
    rg = final_state["reasoning_graph"]
    cons = next(n for n in rg["nodes"] if n["id"] == "consensus:verdict")
    assert cfs[0]["scenario_id"] in cons["provenance"]["counterfactual_scenario_ids"]

    # Failure isolation
    def _boom(self, *args, **kwargs):
        raise RuntimeError("simulated counterfactual crash")

    monkeypatch.setattr(CounterfactualAgent, "simulate_scenarios", _boom)
    out = graph_nodes.counterfactual_node({"session_id": "sess-cf-err", "disease_trajectory": final_state["disease_trajectory"]})
    assert "Counterfactual simulation unavailable" in out["warnings"][0]

