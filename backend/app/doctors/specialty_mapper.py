"""Deterministic, explainable consensus-to-specialty mapping engine (Step 14.2)."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Dict, Iterable, List, Optional, Sequence, Tuple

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
    uncertainty_note: Optional[str]


DEFAULT_SPECIALTY_RULES: Tuple[SpecialtyMappingRule, ...] = (
    SpecialtyMappingRule(
        rule_id="rule_cardiology",
        disease_category="cardiovascular",
        keywords=(
            "cardiovascular",
            "coronary",
            "acute_coronary_syndrome",
            "acs",
            "angina",
            "myocardial_infarction",
            "hypertension",
            "hypertensive",
            "heart_failure",
            "arrhythmia",
            "atrial_fibrillation",
            "atherosclerosis",
            "dyslipidemia",
            "cardiac",
            "framingham",
        ),
        target_specialty=normalize_specialty_name("Cardiology"),
        specialty_label="Cardiology",
        reason_template="Matched Cardiology for consensus cardiovascular finding '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_endocrinology",
        disease_category="glycemic_endocrine",
        keywords=(
            "diabetes",
            "type_2_diabetes",
            "type_1_diabetes",
            "diabetic_ketoacidosis",
            "dka",
            "hhs",
            "hyperosmolar",
            "hyperglycemia",
            "hypoglycemia",
            "prediabetes",
            "glycemic",
            "hba1c",
            "findrisc",
            "thyroid",
            "endocrine",
            "metabolic_syndrome",
            "insulin_resistance",
        ),
        target_specialty=normalize_specialty_name("Endocrinology"),
        specialty_label="Endocrinology",
        reason_template="Matched Endocrinology for consensus glycemic/endocrine finding '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_nephrology",
        disease_category="renal",
        keywords=(
            "renal",
            "kidney",
            "chronic_kidney_disease",
            "ckd",
            "nephropathy",
            "acute_kidney_injury",
            "aki",
            "proteinuria",
            "albuminuria",
            "egfr",
            "ckd_epi",
        ),
        target_specialty=normalize_specialty_name("Nephrology"),
        specialty_label="Nephrology",
        reason_template="Matched Nephrology for consensus renal finding '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_pulmonology",
        disease_category="respiratory",
        keywords=(
            "pulmonary",
            "respiratory",
            "asthma",
            "copd",
            "pneumonia",
            "bronchitis",
            "dyspnea",
            "hypoxemia",
            "pleural",
        ),
        target_specialty=normalize_specialty_name("Pulmonology"),
        specialty_label="Pulmonology",
        reason_template="Matched Pulmonology for consensus respiratory finding '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_neurology",
        disease_category="neurological",
        keywords=(
            "neurological",
            "neurology",
            "stroke",
            "tia",
            "cerebrovascular",
            "migraine",
            "seizure",
            "epilepsy",
            "neuropathy",
            "vertigo",
        ),
        target_specialty=normalize_specialty_name("Neurology"),
        specialty_label="Neurology",
        reason_template="Matched Neurology for consensus neurological finding '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_gastroenterology",
        disease_category="gastrointestinal",
        keywords=(
            "gastrointestinal",
            "gastro",
            "gastritis",
            "gerd",
            "hepatitis",
            "cirrhosis",
            "gastroenteritis",
            "peptic_ulcer",
            "pancreatitis",
            "hepatic",
            "bowel",
        ),
        target_specialty=normalize_specialty_name("Gastroenterology"),
        specialty_label="Gastroenterology",
        reason_template="Matched Gastroenterology for consensus gastrointestinal finding '{source}'.",
        priority=1,
    ),
    SpecialtyMappingRule(
        rule_id="rule_internal_medicine",
        disease_category="general_multisystem",
        keywords=(
            "multisystem",
            "systemic",
            "general_internal",
            "internal_medicine",
            "undifferentiated",
        ),
        target_specialty=normalize_specialty_name("Internal Medicine"),
        specialty_label="Internal Medicine",
        reason_template="Matched Internal Medicine for multisystem/general consensus finding '{source}'.",
        priority=2,
    ),
    SpecialtyMappingRule(
        rule_id="rule_general_practice",
        disease_category="primary_care",
        keywords=(
            "general_practice",
            "primary_care",
            "routine_screening",
            "preventive_general",
        ),
        target_specialty=normalize_specialty_name("General Practice"),
        specialty_label="General Practice",
        reason_template="Matched General Practice for primary-care consensus category '{source}'.",
        priority=3,
    ),
)

_UNCERTAIN_OUTCOMES = frozenset(
    {"unresolved_divergence", "insufficient_evidence", "weak_consensus"}
)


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


def map_consensus_to_specialties(
    consensus_verdict: Optional[Dict[str, Any]],
    rules: Sequence[SpecialtyMappingRule] = DEFAULT_SPECIALTY_RULES,
) -> SpecialtyMappingResult:
    """Deterministically map consensus disease categories/findings to normalized specialties.

    - Preserves source category and rationale for every match.
    - Handles unknown, missing, conflicting, or uncertain consensus safely without
      fabricating diagnoses or inflating severity.
    """
    if not isinstance(consensus_verdict, dict) or not consensus_verdict:
        return SpecialtyMappingResult(
            matches=[],
            unmatched_categories=[],
            is_uncertain_consensus=True,
            uncertainty_note="Consensus verdict is missing or empty; no specialty mapped.",
        )

    outcome = str(consensus_verdict.get("overall_outcome") or "").strip().lower()
    doubt_raw = consensus_verdict.get("global_epistemic_doubt_score")
    doubt_score = float(doubt_raw) if isinstance(doubt_raw, (int, float)) else 0.0
    is_uncertain = outcome in _UNCERTAIN_OUTCOMES or doubt_score >= 0.5

    uncertainty_note: Optional[str] = None
    if is_uncertain:
        uncertainty_note = (
            "Consensus reflects epistemic uncertainty or unresolved disagreement "
            f"(outcome='{outcome or 'unknown'}', doubt={doubt_score:.2f}); "
            "specialty suggestions are non-definitive."
        )

    categories = _extract_consensus_categories(consensus_verdict)
    matches_by_specialty: Dict[str, SpecialtyMatch] = {}
    unmatched: List[str] = []

    for source_field, raw_cat, base_prio in categories:
        norm_cat = _normalize_term(raw_cat)
        if not norm_cat:
            continue

        matched_any = False
        for rule in rules:
            if any(kw in norm_cat or norm_cat in kw for kw in rule.keywords):
                matched_any = True
                effective_prio = base_prio + rule.priority
                reason = rule.reason_template.format(source=raw_cat)
                if is_uncertain:
                    reason += " (Non-definitive: consensus carries unresolved uncertainty.)"
                existing = matches_by_specialty.get(rule.target_specialty)
                if existing is None or effective_prio < existing.priority:
                    matches_by_specialty[rule.target_specialty] = SpecialtyMatch(
                        specialty_key=rule.target_specialty,
                        specialty_label=rule.specialty_label,
                        source_category=raw_cat,
                        source_field=source_field,
                        reason=reason,
                        priority=effective_prio,
                        rule_id=rule.rule_id,
                    )
        if not matched_any:
            unmatched.append(raw_cat)

    ordered_matches = sorted(
        matches_by_specialty.values(),
        key=lambda m: (m.priority, m.specialty_key),
    )

    return SpecialtyMappingResult(
        matches=ordered_matches,
        unmatched_categories=unmatched,
        is_uncertain_consensus=is_uncertain,
        uncertainty_note=uncertainty_note,
    )

