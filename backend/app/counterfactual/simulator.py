"""Counterfactual Lifestyle Simulator Engine (Step 13.3).

Evaluates hypothetical lifestyle interventions against a Step 13.2 baseline
DiseaseTrajectoryResult without inventing causal claims, overriding clinical
safety warnings, or fabricating missing baseline clinical history.
"""

from typing import Any, Dict, List, Optional, Tuple
import uuid

from app.schemas.counterfactual import (
    CounterfactualHorizonComparison,
    CounterfactualSimulationResult,
    InterventionEvaluation,
    InterventionSpec,
)
from app.schemas.trajectory import DiseaseTrajectoryResult, TrajectoryDirection


_VALID_DIET_PATTERNS = frozenset({"mediterranean", "dash", "low_sodium", "low_glycemic"})
_VALID_SMOKING_TARGETS = frozenset({"quit", "reduced"})


class CounterfactualLifestyleSimulator:
    """Heuristic scenario simulator anchored to Step 13.2 baseline trajectories."""

    MODEL_VERSION = "counterfactual_lifestyle_simulator_v1.0.0"

    def simulate(
        self,
        *,
        baseline_forecast: DiseaseTrajectoryResult,
        interventions: List[InterventionSpec],
        medical_history_data: Optional[Dict[str, Any]] = None,
        disease_domain: str = "cardiovascular",
    ) -> CounterfactualSimulationResult:
        """Simulate hypothetical lifestyle changes relative to baseline_forecast."""
        scenario_id = f"CF-{uuid.uuid4().hex[:10]}"
        preserved_warnings = list(baseline_forecast.preserved_safety_warnings or [])
        doubt = float(baseline_forecast.epistemic_doubt_score or 0.0)

        base_limitations = [
            "Counterfactual projections are heuristic scenario comparisons, not randomized clinical trial estimates.",
            "Correlation in observational guidelines does not establish individual causal risk reduction.",
            "Simulated lifestyle improvements do not replace medical therapy or clinical safety alerts.",
        ] + list(baseline_forecast.limitations or [])

        # Abstain when baseline lacks sufficient clinical data
        if (
            baseline_forecast.overall_direction == TrajectoryDirection.INSUFFICIENT_DATA
            or baseline_forecast.current_risk_percent is None
            or not baseline_forecast.horizons
        ):
            return CounterfactualSimulationResult(
                scenario_id=scenario_id,
                baseline_forecast_id=baseline_forecast.forecast_id,
                patient_id=baseline_forecast.patient_id,
                analysis_session_id=baseline_forecast.analysis_session_id,
                disease_domain=disease_domain,
                status="insufficient_baseline_data",
                model_version=self.MODEL_VERSION,
                baseline_direction=baseline_forecast.overall_direction.value,
                counterfactual_direction=TrajectoryDirection.INSUFFICIENT_DATA.value,
                interventions_evaluated=[
                    InterventionEvaluation(
                        intervention_type=spec.intervention_type,
                        status="not_applicable",
                        supported=False,
                        reason="Baseline trajectory has insufficient clinical observations; simulation abstained.",
                    )
                    for spec in interventions
                ],
                horizon_comparisons=[],
                preserved_safety_warnings=preserved_warnings,
                assumptions=[],
                limitations=base_limitations,
                evidence_references=list(baseline_forecast.input_evidence_references or []),
                epistemic_doubt_score=doubt,
            )

        evaluations: List[InterventionEvaluation] = []
        assumptions: List[str] = []
        evidence_refs: List[str] = list(baseline_forecast.input_evidence_references or [])
        applied_drifts: List[float] = []
        seen_types: set[str] = set()

        for spec in interventions:
            itype_norm = spec.intervention_type.strip().lower()
            if itype_norm in seen_types:
                evaluations.append(
                    InterventionEvaluation(
                        intervention_type=itype_norm,
                        status="invalid",
                        supported=False,
                        evidence_strength="insufficient",
                        reason=f"Duplicate or conflicting intervention '{itype_norm}' in the same scenario.",
                    )
                )
                continue
            seen_types.add(itype_norm)
            ev = self._evaluate_intervention(spec, medical_history_data=medical_history_data)
            evaluations.append(ev)
            assumptions.extend(ev.assumptions)
            if ev.evidence_reference:
                evidence_refs.append(ev.evidence_reference)
            if ev.status == "applied" and ev.monthly_drift_adjustment is not None:
                applied_drifts.append(ev.monthly_drift_adjustment)

        evidence_refs = list(dict.fromkeys(evidence_refs))
        assumptions = list(dict.fromkeys(assumptions))

        has_unsupported = any(not e.supported or e.status in ("unsupported", "invalid") for e in evaluations)
        if not applied_drifts:
            status_val = "unsupported" if has_unsupported else "not_applicable"
            return CounterfactualSimulationResult(
                scenario_id=scenario_id,
                baseline_forecast_id=baseline_forecast.forecast_id,
                patient_id=baseline_forecast.patient_id,
                analysis_session_id=baseline_forecast.analysis_session_id,
                disease_domain=disease_domain,
                status=status_val,
                model_version=self.MODEL_VERSION,
                baseline_direction=baseline_forecast.overall_direction.value,
                counterfactual_direction=baseline_forecast.overall_direction.value,
                interventions_evaluated=evaluations,
                horizon_comparisons=[],
                preserved_safety_warnings=preserved_warnings,
                assumptions=assumptions,
                limitations=base_limitations,
                evidence_references=evidence_refs,
                epistemic_doubt_score=doubt,
            )

        # Sub-additive diminishing-returns aggregation for combined lifestyle interventions
        n_applied = len(applied_drifts)
        diminishing_factor = 1.0 / (1.0 + 0.15 * max(0, n_applied - 1))
        net_monthly_adj = max(-1.5, sum(applied_drifts) * diminishing_factor)
        if n_applied > 1:
            assumptions.append(
                f"Combined {n_applied} interventions with sub-additive diminishing-returns factor ({diminishing_factor:.2f})."
            )

        comparisons: List[CounterfactualHorizonComparison] = []
        last_cf_risk = float(baseline_forecast.current_risk_percent)
        for hp in baseline_forecast.horizons:
            if hp.projected_risk_percent is None:
                continue
            months = hp.horizon_days / 30.0
            cf_risk = round(max(1.0, min(99.0, hp.projected_risk_percent + net_monthly_adj * months)), 2)
            delta = round(cf_risk - hp.projected_risk_percent, 2)

            # Counterfactual intervals widen slightly vs. baseline to reflect intervention adherence uncertainty
            base_half = (
                (hp.uncertainty_upper_percent - hp.uncertainty_lower_percent) / 2.0
                if hp.uncertainty_upper_percent is not None and hp.uncertainty_lower_percent is not None
                else 5.0
            )
            cf_half = round(min(40.0, base_half + 1.5 + (1.0 * (months ** 0.5))), 2)
            cf_low = round(max(0.0, cf_risk - cf_half), 2)
            cf_high = round(min(100.0, cf_risk + cf_half), 2)

            comparisons.append(
                CounterfactualHorizonComparison(
                    horizon_days=hp.horizon_days,
                    horizon_label=hp.horizon_label,
                    baseline_risk_percent=hp.projected_risk_percent,
                    counterfactual_risk_percent=cf_risk,
                    delta_risk_percent=delta,
                    baseline_lower_percent=hp.uncertainty_lower_percent,
                    baseline_upper_percent=hp.uncertainty_upper_percent,
                    counterfactual_lower_percent=cf_low,
                    counterfactual_upper_percent=cf_high,
                )
            )
            last_cf_risk = cf_risk

        base_curr = float(baseline_forecast.current_risk_percent)
        if last_cf_risk - base_curr >= 1.5:
            cf_dir = TrajectoryDirection.WORSENING.value
        elif last_cf_risk - base_curr <= -1.5:
            cf_dir = TrajectoryDirection.IMPROVING.value
        else:
            cf_dir = TrajectoryDirection.STABLE.value

        final_status = "partial_unsupported" if has_unsupported else "completed"
        return CounterfactualSimulationResult(
            scenario_id=scenario_id,
            baseline_forecast_id=baseline_forecast.forecast_id,
            patient_id=baseline_forecast.patient_id,
            analysis_session_id=baseline_forecast.analysis_session_id,
            disease_domain=disease_domain,
            status=final_status,
            model_version=self.MODEL_VERSION,
            baseline_direction=baseline_forecast.overall_direction.value,
            counterfactual_direction=cf_dir,
            interventions_evaluated=evaluations,
            horizon_comparisons=comparisons,
            preserved_safety_warnings=preserved_warnings,
            assumptions=assumptions,
            limitations=base_limitations,
            evidence_references=evidence_refs,
            epistemic_doubt_score=doubt,
        )

    @staticmethod
    def _evaluate_intervention(
        spec: InterventionSpec,
        *,
        medical_history_data: Optional[Dict[str, Any]] = None,
    ) -> InterventionEvaluation:
        itype = spec.intervention_type.strip().lower()
        params = spec.parameters or {}

        if itype == "physical_activity":
            raw_mins = params.get("target_minutes_per_week")
            if raw_mins is None or isinstance(raw_mins, bool):
                return InterventionEvaluation(
                    intervention_type=itype,
                    status="invalid",
                    supported=False,
                    reason="physical_activity requires numeric 'target_minutes_per_week' (0..600).",
                )
            try:
                mins = float(raw_mins)
            except (TypeError, ValueError):
                return InterventionEvaluation(
                    intervention_type=itype,
                    status="invalid",
                    supported=False,
                    reason="Invalid numeric value for 'target_minutes_per_week'.",
                )
            if mins < 0 or mins > 600:
                return InterventionEvaluation(
                    intervention_type=itype,
                    status="invalid",
                    supported=False,
                    reason="target_minutes_per_week must be between 0 and 600.",
                )
            if mins < 60:
                return InterventionEvaluation(
                    intervention_type=itype,
                    status="not_applicable",
                    supported=True,
                    monthly_drift_adjustment=0.0,
                    evidence_reference="AHA/ACC_Physical_Activity_Guideline",
                    evidence_strength="guideline_consensus",
                    reason="Below 60 min/week threshold; negligible modeled drift change.",
                )
            adj = -round(min(0.45, (mins / 150.0) * 0.30), 4)
            return InterventionEvaluation(
                intervention_type=itype,
                status="applied",
                supported=True,
                monthly_drift_adjustment=adj,
                evidence_reference="AHA/ACC_Physical_Activity_Guideline",
                evidence_strength="guideline_consensus",
                assumptions=[f"Assumes sustained {mins:.0f} min/week moderate aerobic activity."],
            )

        if itype == "smoking_cessation":
            target = str(params.get("target_status") or "quit").strip().lower()
            if target not in _VALID_SMOKING_TARGETS:
                return InterventionEvaluation(
                    intervention_type=itype,
                    status="invalid",
                    supported=False,
                    reason="smoking_cessation 'target_status' must be 'quit' or 'reduced'.",
                )
            hist = medical_history_data or {}
            smoking_status = str(hist.get("smoking_status") or "").strip().lower()
            if smoking_status in ("never", "non_smoker", "non-smoker"):
                return InterventionEvaluation(
                    intervention_type=itype,
                    status="not_applicable",
                    supported=True,
                    monthly_drift_adjustment=0.0,
                    evidence_reference="USPSTF_Tobacco_Cessation",
                    evidence_strength="guideline_consensus",
                    reason="Patient documented as non-smoker; smoking cessation not applicable.",
                )
            adj = -0.50 if target == "quit" else -0.25
            return InterventionEvaluation(
                intervention_type=itype,
                status="applied",
                supported=True,
                monthly_drift_adjustment=adj,
                evidence_reference="USPSTF_Tobacco_Cessation",
                evidence_strength="guideline_consensus",
                assumptions=[f"Assumes sustained tobacco {target} without relapse."],
            )

        if itype == "dietary_modification":
            pattern = str(params.get("diet_pattern") or "mediterranean").strip().lower()
            if pattern not in _VALID_DIET_PATTERNS:
                return InterventionEvaluation(
                    intervention_type=itype,
                    status="invalid",
                    supported=False,
                    reason=f"diet_pattern must be one of {sorted(_VALID_DIET_PATTERNS)}.",
                )
            return InterventionEvaluation(
                intervention_type=itype,
                status="applied",
                supported=True,
                monthly_drift_adjustment=-0.25,
                evidence_reference="AHA_ACC_Dietary_Pattern_2019",
                evidence_strength="guideline_consensus",
                assumptions=[f"Assumes adherence to '{pattern}' dietary pattern."],
            )

        if itype == "sleep_consistency":
            raw_hrs = params.get("target_hours_per_night")
            if raw_hrs is None or isinstance(raw_hrs, bool):
                return InterventionEvaluation(
                    intervention_type=itype,
                    status="invalid",
                    supported=False,
                    reason="sleep_consistency requires numeric 'target_hours_per_night' (4.0..11.0).",
                )
            try:
                hrs = float(raw_hrs)
            except (TypeError, ValueError):
                return InterventionEvaluation(
                    intervention_type=itype,
                    status="invalid",
                    supported=False,
                    reason="Invalid numeric value for 'target_hours_per_night'.",
                )
            if hrs < 4.0 or hrs > 11.0:
                return InterventionEvaluation(
                    intervention_type=itype,
                    status="invalid",
                    supported=False,
                    reason="target_hours_per_night must be between 4.0 and 11.0.",
                )
            adj = -0.10 if 7.0 <= hrs <= 9.0 else 0.0
            return InterventionEvaluation(
                intervention_type=itype,
                status="applied" if adj != 0.0 else "not_applicable",
                supported=True,
                monthly_drift_adjustment=adj,
                evidence_reference="AHA_Life_Essential_8_Sleep",
                evidence_strength="observational_limited",
                assumptions=[
                    f"Assumes consistent {hrs:.1f} h/night sleep; observational evidence only (does not prove causality)."
                ],
            )

        return InterventionEvaluation(
            intervention_type=itype,
            status="unsupported",
            supported=False,
            evidence_strength="insufficient",
            reason=f"Intervention '{itype}' lacks validated clinical model support; no risk change simulated.",
        )

