"""Deterministic, explainable consensus-to-specialty mapping engine (Step 14.2)."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Dict, List, Optional, Sequence, Tuple

from app.database.models import normalize_specialty_name


@dataclass(frozen=True)
class SpecialtyMappingRule:
    """Declarative rule mapping clinical disease categories/terms to a normalized specialty."""

    rule_id: str
    disease_category: str
    keywords: Tuple[str, ...]
    target_specialty: str
    specialty_label: str
    reason_template: str
    priority: int = 1


@dataclass(frozen=True)
class SpecialtyMatch:
    """Explainable specialty match derived from consensus findings."""

    specialty_key: str
    specialty_label: str
    source_category: str
    source_field: str
    reason: str
    priority: int
    rule_id: str


@dataclass(frozen=True)
class SpecialtyMappingResult:
    """Complete output of deterministic specialty resolution."""

    matches: List[SpecialtyMatch]
    unmatched_categories: List[str]
    is_uncertain_consensus: bool
    uncertainty_state: Optional[str]
    uncertainty_note: Optional[str]


# Ordered from specific established disease categories to general primary/internal care.
# Isolated risk factors and screening scores (e.g., Framingham, FINDRISC, dyslipidemia,
# uncomplicated hypertension, hyperglycemia) map to General Practice or Internal Medicine
# rather than automatically triggering sub-specialist referrals.
DEFAULT_SPECIALTY_RULES: Tuple[SpecialtyMappingRule, ...] = (
    SpecialtyMappingRule(
        rule_id="rule_cardiology_established",
        disease_category="cardiovascular_disease",
        keywords=(
            "coronary_artery_disease",
            "acute_coronary_syndrome",
            "myocardial_infarction",
            "angina",
            "hypertensive_emergency",
            "heart_failure",
            "arrhythmia",
            "atrial_fibrillation",
            "atherosclerosis",
            "cardiovascular_disease",
            "cardiomyopathy",
            "valvular",
        ),
        target_specialty=normalize_specialty_name("Cardiology"),
        specialty_label="Cardiology",
        reason_template="Matched Cardiology for established/acute cardiovascular finding '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_endocrinology_established",
        disease_category="glycemic_endocrine_disease",
        keywords=(
            "type_1_diabetes",
            "type_2_diabetes",
            "diabetes_mellitus",
            "diabetic_ketoacidosis",
            "dka",
            "hyperosmolar",
            "hhs",
            "hypothyroidism",
            "hyperthyroidism",
            "thyroid_disease",
            "endocrine_disorder",
        ),
        target_specialty=normalize_specialty_name("Endocrinology"),
        specialty_label="Endocrinology",
        reason_template="Matched Endocrinology for established/acute endocrine condition '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_nephrology_established",
        disease_category="renal_disease",
        keywords=(
            "chronic_kidney_disease",
            "ckd",
            "renal_failure",
            "nephropathy",
            "acute_kidney_injury",
            "aki",
            "glomerulonephritis",
            "proteinuria",
        ),
        target_specialty=normalize_specialty_name("Nephrology"),
        specialty_label="Nephrology",
        reason_template="Matched Nephrology for established/acute renal condition '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_pulmonology_established",
        disease_category="respiratory_disease",
        keywords=(
            "asthma",
            "copd",
            "pneumonia",
            "pulmonary_embolism",
            "pulmonary_fibrosis",
            "respiratory_failure",
            "bronchiectasis",
            "pleural_effusion",
        ),
        target_specialty=normalize_specialty_name("Pulmonology"),
        specialty_label="Pulmonology",
        reason_template="Matched Pulmonology for established/acute respiratory condition '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_neurology_established",
        disease_category="neurological_disease",
        keywords=(
            "stroke",
            "tia",
            "cerebrovascular",
            "seizure",
            "epilepsy",
            "migraine",
            "peripheral_neuropathy",
            "parkinson",
            "multiple_sclerosis",
        ),
        target_specialty=normalize_specialty_name("Neurology"),
        specialty_label="Neurology",
        reason_template="Matched Neurology for established/acute neurological condition '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_gastroenterology_established",
        disease_category="gastrointestinal_disease",
        keywords=(
            "gastritis",
            "gerd",
            "hepatitis",
            "cirrhosis",
            "peptic_ulcer",
            "pancreatitis",
            "inflammatory_bowel_disease",
            "ibd",
            "celiac",
        ),
        target_specialty=normalize_specialty_name("Gastroenterology"),
        specialty_label="Gastroenterology",
        reason_template="Matched Gastroenterology for established/acute gastrointestinal condition '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_internal_medicine_risk_or_multisystem",
        disease_category="cardiometabolic_risk_or_multisystem",
        keywords=(
            "hypertension",
            "essential_hypertension",
            "dyslipidemia",
            "hyperlipidemia",
            "hyperglycemia",
            "metabolic_syndrome",
            "multisystem",
            "systemic",
            "internal_medicine",
            "undifferentiated",
        ),
        target_specialty=normalize_specialty_name("Internal Medicine"),
        specialty_label="Internal Medicine",
        reason_template=(
            "Matched Internal Medicine for risk factor or multisystem finding '{source}' "
            "(general physician management rather than automatic sub-specialist referral)."
        ),
        priority=2,
    ),
    SpecialtyMappingRule(
        rule_id="rule_general_practice_screening",
        disease_category="screening_or_primary_care",
        keywords=(
            "framingham",
            "findrisc",
            "prediabetes",
            "impaired_fasting_glucose",
            "routine_screening",
            "preventive_screening",
            "general_practice",
            "primary_care",
        ),
        target_specialty=normalize_specialty_name("General Practice"),
        specialty_label="General Practice",
        reason_template=(
            "Matched General Practice for screening score or primary-care finding '{source}' "
            "(routine follow-up rather than automatic sub-specialist referral)."
        ),
        priority=3,
    ),
)

_INSUFFICIENT_OUTCOMES = frozenset({"insufficient_evidence"})
_UNRESOLVED_OUTCOMES = frozenset({"unresolved_divergence", "unresolved_consensus"})
_WEAK_OUTCOMES = frozenset({"weak_consensus", "partial_consensus"})
_UNCERTAIN_OUTCOMES = _INSUFFICIENT_OUTCOMES | _UNRESOLVED_OUTCOMES | _WEAK_OUTCOMES


def _normalize_term(term: str) -> str:
    return normalize_specialty_name(term)


def _extract_consensus_categories(
    consensus_verdict: Optional[Dict[str, Any]],
) -> List[Tuple[str, str, int]]:
    """Extract (source_field, raw_category, base_priority) pairs from authoritative consensus."""
    if not isinstance(consensus_verdict, dict):
        return []

    extracted: List[Tuple[str, str, int]] = []
    field_specs = (
        ("safety_critical_diagnoses", 0),
        ("primary_diagnoses", 1),
        ("secondary_diagnoses", 2),
        ("differential_diagnoses", 3),
    )
    for field_name, base_prio in field_specs:
        items = consensus_verdict.get(field_name)
        if isinstance(items, list):
            for item in items:
                if isinstance(item, str) and item.strip():
                    extracted.append((field_name, item.strip(), base_prio))

    warnings = consensus_verdict.get("clinical_safety_warnings")
    if isinstance(warnings, list):
        for w in warnings:
            if isinstance(w, dict):
                cond = w.get("condition_name")
                if isinstance(cond, str) and cond.strip():
                    extracted.append(("clinical_safety_warnings", cond.strip(), 0))

    for scalar_key in ("disease_category", "disease_domain", "primary_category"):
        val = consensus_verdict.get(scalar_key)
        if isinstance(val, str) and val.strip():
            extracted.append((scalar_key, val.strip(), 1))

    return extracted


def _rule_matches(norm_cat: str, rule: SpecialtyMappingRule) -> bool:
    return any(kw == norm_cat or kw in norm_cat for kw in rule.keywords)


def map_consensus_to_specialties(
    consensus_verdict: Optional[Dict[str, Any]],
    rules: Sequence[SpecialtyMappingRule] = DEFAULT_SPECIALTY_RULES,
) -> SpecialtyMappingResult:
    """Deterministically map consensus disease categories/findings to normalized specialties.

    - Distinguishes established disease categories from screening scores and isolated risk factors.
    - Preserves source category and rationale for every match.
    - Handles unknown, missing, insufficient, or uncertain consensus safely without guessing.
    """
    if not isinstance(consensus_verdict, dict) or not consensus_verdict:
        return SpecialtyMappingResult(
            matches=[],
            unmatched_categories=[],
            is_uncertain_consensus=True,
            uncertainty_state="missing_consensus",
            uncertainty_note="Consensus verdict is missing or empty; no specialty mapped.",
        )

    outcome = str(consensus_verdict.get("overall_outcome") or "").strip().lower()
    doubt_raw = consensus_verdict.get("global_epistemic_doubt_score")
    doubt_score = float(doubt_raw) if isinstance(doubt_raw, (int, float)) else 0.0
    is_uncertain = outcome in _UNCERTAIN_OUTCOMES or doubt_score >= 0.5

    uncertainty_state: Optional[str] = None
    uncertainty_note: Optional[str] = None
    if outcome in _INSUFFICIENT_OUTCOMES:
        uncertainty_state = "insufficient_evidence"
    elif outcome in _UNRESOLVED_OUTCOMES:
        uncertainty_state = "unresolved_divergence"
    elif outcome in _WEAK_OUTCOMES:
        uncertainty_state = "weak_consensus"
    elif doubt_score >= 0.5:
        uncertainty_state = "high_epistemic_doubt"

    if is_uncertain:
        uncertainty_note = (
            f"Consensus carries uncertainty state '{uncertainty_state}' "
            f"(outcome='{outcome or 'unknown'}', doubt={doubt_score:.2f}); "
            "specialty suggestions are non-definitive."
        )

    categories = _extract_consensus_categories(consensus_verdict)
    has_safety_critical = any(
        field in {"safety_critical_diagnoses", "clinical_safety_warnings"}
        for field, _, _ in categories
    )
    has_primary = any(field == "primary_diagnoses" for field, _, _ in categories)

    if outcome in _INSUFFICIENT_OUTCOMES and not (has_primary or has_safety_critical):
        return SpecialtyMappingResult(
            matches=[],
            unmatched_categories=[raw for _, raw, _ in categories],
            is_uncertain_consensus=True,
            uncertainty_state=uncertainty_state,
            uncertainty_note=(
                "Consensus overall_outcome is 'insufficient_evidence' with no confirmed "
                "primary or safety-critical diagnoses; returning no specialty match rather than guessing."
            ),
        )

    if outcome in _UNRESOLVED_OUTCOMES and not (has_primary or has_safety_critical):
        return SpecialtyMappingResult(
            matches=[],
            unmatched_categories=[raw for _, raw, _ in categories],
            is_uncertain_consensus=True,
            uncertainty_state=uncertainty_state,
            uncertainty_note=(
                "Consensus overall_outcome is unresolved with only differential/secondary items "
                "and no confirmed primary or safety-critical finding; returning no specialty match rather than guessing."
            ),
        )

    matches_by_specialty: Dict[str, SpecialtyMatch] = {}
    unmatched: List[str] = []

    for source_field, raw_cat, base_prio in categories:
        norm_cat = _normalize_term(raw_cat)
        if not norm_cat:
            continue

        matched_rule: Optional[SpecialtyMappingRule] = None
        for rule in rules:
            if _rule_matches(norm_cat, rule):
                matched_rule = rule
                break

        if matched_rule is None:
            unmatched.append(raw_cat)
            continue

        effective_prio = base_prio + matched_rule.priority
        reason = matched_rule.reason_template.format(source=raw_cat)
        if is_uncertain:
            reason += " (Non-definitive: consensus carries unresolved uncertainty.)"
        existing = matches_by_specialty.get(matched_rule.target_specialty)
        if existing is None or effective_prio < existing.priority:
            matches_by_specialty[matched_rule.target_specialty] = SpecialtyMatch(
                specialty_key=matched_rule.target_specialty,
                specialty_label=matched_rule.specialty_label,
                source_category=raw_cat,
                source_field=source_field,
                reason=reason,
                priority=effective_prio,
                rule_id=matched_rule.rule_id,
            )

    ordered_matches = sorted(
        matches_by_specialty.values(),
        key=lambda m: (m.priority, m.specialty_key),
    )

    return SpecialtyMappingResult(
        matches=ordered_matches,
        unmatched_categories=unmatched,
        is_uncertain_consensus=is_uncertain,
        uncertainty_state=uncertainty_state,
        uncertainty_note=uncertainty_note,
    )
