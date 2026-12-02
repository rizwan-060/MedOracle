"""Counterfactual Lifestyle Simulator Agent (Step 13.3)."""

import logging
from typing import Any, Dict, List, Optional

from app.agents.disease_trajectory_agent import DiseaseTrajectoryAgent
from app.counterfactual.simulator import CounterfactualLifestyleSimulator
from app.schemas.counterfactual import CounterfactualSimulationResult, InterventionSpec
from app.schemas.trajectory import DiseaseTrajectoryResult

logger = logging.getLogger("agents.counterfactual")


class CounterfactualAgent:
    """Agent orchestrating Step 13.2 baseline reuse and Step 13.3 counterfactual simulation."""

    agent_role: str = "Counterfactual Lifestyle Simulator"

    def __init__(self) -> None:
        self.trajectory_agent = DiseaseTrajectoryAgent()
        self.simulator = CounterfactualLifestyleSimulator()

    def simulate_scenarios(
        self,
        *,
        interventions: List[InterventionSpec],
        baseline_forecast: Optional[DiseaseTrajectoryResult] = None,
        patient_id: Optional[str] = None,
        analysis_session_id: Optional[str] = None,
        lab_history: Optional[List[Dict[str, Any]]] = None,
        symptom_history: Optional[List[Dict[str, Any]]] = None,
        medical_history_data: Optional[Dict[str, Any]] = None,
        clinical_scores: Optional[Dict[str, Any]] = None,
        ml_predictions: Optional[Dict[str, Any]] = None,
        consensus_resolution: Optional[Dict[str, Any]] = None,
        horizons_days: Optional[List[int]] = None,
        disease_domain: str = "cardiovascular",
        current_risk_percent: Optional[float] = None,
        epistemic_doubt_score: Optional[float] = None,
    ) -> CounterfactualSimulationResult:
        """Reuse baseline_forecast or generate one via Step 13.2, then simulate counterfactual."""
        baseline = baseline_forecast
        if baseline is None:
            baseline = self.trajectory_agent.forecast_trajectory(
                patient_id=patient_id,
                analysis_session_id=analysis_session_id,
                lab_history=lab_history,
                symptom_history=symptom_history,
                medical_history_data=medical_history_data,
                clinical_scores=clinical_scores,
                ml_predictions=ml_predictions,
                consensus_resolution=consensus_resolution,
                horizons_days=horizons_days,
                disease_domain=disease_domain,
                current_risk_percent=current_risk_percent,
                epistemic_doubt_score=epistemic_doubt_score,
            )

        result = self.simulator.simulate(
            baseline_forecast=baseline,
            interventions=interventions,
            medical_history_data=medical_history_data,
            disease_domain=disease_domain,
        )
        logger.info(
            "Counterfactual scenario generated (id=%s, baseline=%s, status=%s)",
            result.scenario_id,
            result.baseline_forecast_id,
            result.status,
        )
        return result

