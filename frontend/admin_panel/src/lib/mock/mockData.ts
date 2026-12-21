// Deterministic, PSEUDONYMOUS sample data used when VITE_USE_MOCKS=true.
// Nothing here is real patient data. Patient references are opaque tokens (never names / emails).
import type {
  AdminAuditLog, AdminUserRow, AgentOutputDto, CounterfactualRow, DebateEventDto, Doctor, FeedbackDto,
  FlaggedSession, ForecastRow, LlmTelemetry, OntologyOverview, ParallelOverview, ReasoningGraphDto,
  SessionAudit, TrainedModelDto, TrajectoryCalibration, UnmappedPhraseItem,
} from "@/types";

let seed = 20261219;
const rnd = () => { seed = (seed * 1664525 + 1013904223) % 4294967296; return seed / 4294967296; };
const pick = <T,>(a: T[]) => a[Math.floor(rnd() * a.length)];
const ago = (mins: number) => new Date(Date.now() - mins * 60_000).toISOString();
const hex = (n: number) => Array.from({ length: n }, () => Math.floor(rnd() * 16).toString(16)).join("");
const uuid = () => `${hex(8)}-${hex(4)}-4${hex(3)}-a${hex(3)}-${hex(12)}`;

// ---------- users ----------
export const users: AdminUserRow[] = Array.from({ length: 27 }, (_, i) => ({
  id: uuid(),
  contact_masked: `${pick(["h", "m", "a", "s", "z", "r", "k"])}***@${pick(["g", "y", "o"])}***.com`,
  is_active: i % 9 !== 4,
  is_verified: i % 4 !== 0,
  created_at: ago(60 * 24 * (3 + i * 5)),
  updated_at: ago(60 * (i + 1)),
  assessment_count: Math.floor(rnd() * 14),
}));

// ---------- doctors ----------
const specialties: [string, string | null][] = [
  ["Cardiology", "Interventional"], ["Endocrinology", "Diabetology"], ["Nephrology", null], ["General Medicine", null],
  ["Cardiology", "Electrophysiology"], ["Internal Medicine", null], ["Neurology", "Stroke"], ["Pulmonology", null],
];
const places: [string, string][] = [["Lahore", "Gulberg"], ["Lahore", "DHA"], ["Lahore", "Johar Town"], ["Multan", "Cantt"], ["Islamabad", "F-8"], ["Karachi", "Clifton"]];
const names = ["Amara Osei", "Bilal Hussain", "Sana Iqbal", "Tariq Mehmood", "Nadia Farooq", "Usman Raza", "Hina Siddiqui", "Imran Qureshi", "Ayesha Malik", "Farhan Ali", "Zainab Khan", "Omar Sheikh", "Maryam Aslam", "Kashif Nadeem", "Rabia Anwar", "Hamza Butt", "Laila Chaudhry", "Danish Javed"];
export const doctors: Doctor[] = names.map((n, i) => {
  const [specialty, sub] = specialties[i % specialties.length];
  const [city, area] = places[i % places.length];
  const synthetic = i % 3 === 0;
  const verified = !synthetic && i % 2 === 0;
  return {
    id: uuid(), name: `Dr. ${n}`, specialty, sub_specialty: sub, qualification: "MBBS, FCPS",
    hospital_clinic: `${area} ${pick(["Medical Center", "Heart Institute", "Clinic", "Hospital"])}`,
    city, area, latitude: 31.4 + rnd() * 0.3, longitude: 74.2 + rnd() * 0.2,
    rating: Math.round((3.6 + rnd() * 1.4) * 10) / 10, rating_count: Math.floor(rnd() * 240),
    consultation_fee: 1500 + Math.floor(rnd() * 20) * 100,
    is_available: i % 5 !== 3, is_verified: verified, is_synthetic: synthetic, is_active: i % 11 !== 7,
    record_source: synthetic ? "seed_script" : pick(["manual", "pmdc_directory", "hospital_site"]),
    last_verified_at: verified ? ago(60 * 24 * (2 + i)) : null,
  };
});

// ---------- sessions / audits ----------
const refs = () => `pt_${hex(8)}`;
export const flagged: FlaggedSession[] = [
  { flags: ["safety_override", "high_epistemic_doubt"], status: "completed", urgency: "immediate", score: 41, doubt: 0.62, rounds: 2, dissent: true },
  { flags: ["minority_dissent"], status: "completed", urgency: "high", score: 58, doubt: 0.41, rounds: 2, dissent: true },
  { flags: ["unresolved_divergence"], status: "completed", urgency: "moderate", score: 47, doubt: 0.55, rounds: 2, dissent: false },
  { flags: ["high_epistemic_doubt"], status: "completed", urgency: "moderate", score: 52, doubt: 0.71, rounds: 1, dissent: false },
  { flags: ["safety_override"], status: "completed", urgency: "immediate", score: 66, doubt: 0.28, rounds: 2, dissent: false },
  { flags: ["minority_dissent", "unresolved_divergence"], status: "completed", urgency: "high", score: 44, doubt: 0.6, rounds: 2, dissent: true },
  { flags: ["high_epistemic_doubt"], status: "running", urgency: "low", score: 0, doubt: 0.68, rounds: 1, dissent: false },
].map((r, i): FlaggedSession => ({
  session_id: uuid(), patient_ref: refs(), status: r.status, urgency_level: r.urgency,
  consensus_score: r.score || null, epistemic_doubt_score: r.doubt, debate_rounds_count: r.rounds,
  has_minority_dissent: r.dissent, flags: r.flags as FlaggedSession["flags"], created_at: ago(40 + i * 180),
}));

const agentCards = (): AgentOutputDto[] => [
  { id: uuid(), agent_role: "symptom", round_number: 1, confidence: 78, findings: "Exertional chest pressure with dyspnoea; red-flag cardiac pattern affirmed, no negation detected.", evidence: ["symptom:chest_pain", "symptom:dyspnoea"], challenges: [], reasoning_chain: ["Extracted affirmed symptoms", "Matched to cardiac differential"] },
  { id: uuid(), agent_role: "laboratory", round_number: 1, confidence: 71, findings: "LDL 210 mg/dL above ATP III optimal range; troponin below assay 99th percentile.", evidence: ["lab:ldl_cholesterol_mg_dl", "lab:cardiac_troponin_ng_ml"], challenges: ["Troponin normal while ischaemic symptoms reported"], reasoning_chain: ["Normalised biomarkers", "Applied reference ranges"] },
  { id: uuid(), agent_role: "medical_history", round_number: 1, confidence: 64, findings: "Hyperlipidaemia on statin with documented consistent adherence; family history inconclusive.", evidence: ["history:medications", "history:conditions"], challenges: ["Statin adherence vs persistently high LDL"], reasoning_chain: ["Reviewed regimen", "Checked pedigree rules"] },
  { id: uuid(), agent_role: "risk_prediction", round_number: 1, confidence: 59, findings: "Framingham 10-year risk and ML estimate differ by > 25 points (different horizons/populations).", evidence: ["score:framingham", "ml:cardio_gb"], challenges: [], reasoning_chain: ["Computed equations", "Detected discordance"] },
];
const events = (): DebateEventDto[] => [
  { sequence_number: 1, event_type: "agent.assessment.completed", agent_role: "symptom", target_agent_role: null, round_number: 1, status: "info", summary: "Symptom agent submitted claim (confidence 78).", created_at: ago(52) },
  { sequence_number: 2, event_type: "contradiction.detected", agent_role: null, target_agent_role: null, round_number: 1, status: "warning", summary: "RULE-A1-ISCHEMIA-TROPONIN: ischaemic symptoms with sub-threshold troponin.", created_at: ago(51) },
  { sequence_number: 3, event_type: "debate.challenge", agent_role: "laboratory", target_agent_role: "symptom", round_number: 1, status: "warning", summary: "Laboratory challenges symptom claim: serial troponin timing not documented.", created_at: ago(50) },
  { sequence_number: 4, event_type: "debate.response", agent_role: "symptom", target_agent_role: "laboratory", round_number: 2, status: "info", summary: "Symptom agent defends: onset < 3 h, early troponin may be falsely negative.", created_at: ago(49) },
  { sequence_number: 5, event_type: "debate.outcome", agent_role: null, target_agent_role: null, round_number: 2, status: "warning", summary: "Partial convergence; minority dissent preserved.", created_at: ago(48) },
  { sequence_number: 6, event_type: "claim.recalibrated", agent_role: "symptom", target_agent_role: null, round_number: 2, status: "info", summary: "Support score 78 → 52 (essential evidence cap).", created_at: ago(47) },
  { sequence_number: 7, event_type: "consensus.completed", agent_role: null, target_agent_role: null, round_number: 2, status: "info", summary: "Outcome: UNRESOLVED_CONSENSUS with EMERGENT ACS safety warning.", created_at: ago(46) },
];
const graph = (): ReasoningGraphDto => ({
  schema_version: "1.0.0", graph_status: "complete", epistemic_doubt_score: 0.62,
  narrative_summary: "Ischaemic symptoms conflict with a single sub-threshold troponin; consensus unresolved, emergency pathway preserved.",
  nodes: [
    { id: "n1", label: "Chest pain + dyspnoea", type: "symptom", confidence: 78, agent_role: "symptom", status: "supported" },
    { id: "n2", label: "LDL 210 mg/dL", type: "lab", confidence: 71, agent_role: "laboratory", status: "supported" },
    { id: "n3", label: "Troponin < 99th pct", type: "lab", confidence: 71, agent_role: "laboratory", status: "conflicting" },
    { id: "n4", label: "Statin + high LDL", type: "history", confidence: 64, agent_role: "medical_history", status: "provisional" },
    { id: "n5", label: "Framingham vs ML gap", type: "risk", confidence: 59, agent_role: "risk_prediction", status: "provisional" },
    { id: "n6", label: "Suspected ACS (safety)", type: "hypothesis", confidence: 52, status: "unresolved" },
    { id: "n7", label: "Consensus: unresolved", type: "consensus", confidence: 47, status: "unresolved" },
  ],
  edges: [
    { source: "n1", target: "n6", relation_type: "supports", label: "symptom pattern" },
    { source: "n3", target: "n6", relation_type: "contradicts", label: "troponin" },
    { source: "n2", target: "n5", relation_type: "supports" },
    { source: "n4", target: "n5", relation_type: "supports" },
    { source: "n5", target: "n7", relation_type: "supports" },
    { source: "n6", target: "n7", relation_type: "supports" },
  ],
});
export const auditFor = (s: FlaggedSession): SessionAudit => ({
  session_id: s.session_id, patient_ref: s.patient_ref, agent_outputs: agentCards(), debate_events: events(), reasoning_graph: graph(),
  consensus_verdict: {
    overall_outcome: s.flags.includes("unresolved_divergence") ? "UNRESOLVED_CONSENSUS" : "PARTIAL_CONSENSUS",
    summary: "Decision-support output only. Safety override preserved; no clinician review has occurred.",
    safety_warnings: s.flags.includes("safety_override") ? [{ condition_name: "Suspected Acute Coronary Syndrome (ACS)", level: "emergent" }] : [],
  },
});

// ---------- forecasting ----------
const horizons = [30, 180, 365] as const;
export const trajectory: TrajectoryCalibration = {
  calibration: horizons.flatMap((h) => [0.1, 0.2, 0.3].map((p, i) => ({ horizon_days: h, predicted_mean: p * (h / 365 + 0.4), observed_rate: p * (h / 365 + 0.4) * (0.85 + rnd() * 0.35), n: 20 + i * 14 }))),
  drift: ["Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].flatMap((m, i) => horizons.map((h) => ({ month: m, horizon_days: h, brier: Math.round((0.12 + i * 0.006 + (h === 365 ? 0.03 : 0) + rnd() * 0.02) * 1000) / 1000 }))),
  forecasts: Array.from({ length: 9 }, (_, i): ForecastRow => {
    const base = 8 + rnd() * 30;
    return {
      id: uuid(), patient_ref: refs(), disease_domain: pick(["cardiovascular", "diabetes", "kidney"]),
      overall_direction: pick(["worsening", "stable", "improving", "uncertain"]), current_risk_percent: Math.round(base * 10) / 10,
      epistemic_doubt_score: Math.round(rnd() * 70) / 100, model_version: "heuristic_trajectory_v1",
      horizons: horizons.map((h, k) => ({ horizon_days: h, risk_percent: Math.round((base + k * 2.2) * 10) / 10, lower: Math.round((base + k * 2.2 - 3 - k * 2) * 10) / 10, upper: Math.round((base + k * 2.2 + 3 + k * 2.4) * 10) / 10 })),
      has_observation: i % 3 === 0, created_at: ago(120 + i * 700),
    };
  }),
};
const interventions = ["quit_smoking", "daily_walking", "weight_loss", "bp_control", "sleep_8h", "intermittent_fasting"];
export const counterfactuals: CounterfactualRow[] = Array.from({ length: 8 }, (_, i) => {
  const set = [pick(interventions), pick(interventions)].filter((v, k, a) => a.indexOf(v) === k);
  return {
    id: uuid(), patient_ref: refs(), status: i % 4 === 3 ? "partial_unsupported" : "completed", interventions: set,
    unsupported_interventions: set.filter((x) => x === "intermittent_fasting" || x === "sleep_8h"), provenance: "heuristic_effect_sizes_v1 (literature-informed, non-validated)",
    is_clinically_validated: false, epistemic_doubt_score: Math.round(rnd() * 80) / 100, created_at: ago(90 + i * 540),
  };
});
export const unsupportedCounts = [{ intervention: "intermittent_fasting", count: 14 }, { intervention: "sleep_8h", count: 9 }, { intervention: "stress_reduction", count: 6 }];

// ---------- ML & ontology ----------
export const models: TrainedModelDto[] = [
  { id: uuid(), name: "cardiovascular_classifier", version: "v3", target_disease: "cardiovascular", algorithm: "GradientBoosting", dataset_source: "UCI Heart Disease (303 rows)", metrics: { roc_auc: 0.89, f1: 0.82, brier: 0.14, recall: 0.86 }, is_active: true, created_at: ago(60 * 24 * 40) },
  { id: uuid(), name: "cardiovascular_classifier", version: "v2", target_disease: "cardiovascular", algorithm: "RandomForest", dataset_source: "UCI Heart Disease (303 rows)", metrics: { roc_auc: 0.86, f1: 0.79, brier: 0.16, recall: 0.8 }, is_active: false, created_at: ago(60 * 24 * 75) },
  { id: uuid(), name: "diabetes_classifier", version: "v2", target_disease: "diabetes", algorithm: "RandomForest", dataset_source: "PIMA Indians Diabetes (768 rows)", metrics: { roc_auc: 0.83, f1: 0.71, brier: 0.17, recall: 0.74 }, is_active: true, created_at: ago(60 * 24 * 38) },
  { id: uuid(), name: "symptom_differential", version: "v1", target_disease: "multi_class_41", algorithm: "MultinomialNB", dataset_source: "Symptom–disease corpus (41 classes)", metrics: { top1_accuracy: 0.97, top3_accuracy: 0.99, macro_f1: 0.96 }, is_active: true, created_at: ago(60 * 24 * 45) },
];
export const feedback: FeedbackDto[] = Array.from({ length: 6 }, (_, i) => ({ id: uuid(), target: pick(["cardiovascular", "diabetes", "symptom_differential"]), label: pick(["confirmed", "disputed", "needs_review"]), status: i % 3 === 0 ? "reviewed" : "pending", created_at: ago(200 + i * 400) } as FeedbackDto));
export const ontology: OntologyOverview = {
  total_canonical_symptoms: 132, total_synonyms: 486, total_dynamic_synonyms: 3,
  canonical_symptoms: ["chest_pain", "breathlessness", "fatigue", "excessive_hunger", "polyuria", "headache", "dizziness", "palpitations", "swelling_legs", "blurred_and_distorted_vision"],
  dynamic_synonyms: { "heart racing": "palpitations", "sugar thirst": "polyuria", "out of breath": "breathlessness" },
};
export const unmapped: UnmappedPhraseItem[] = [
  { phrase: "feels like elephant on chest", occurrence_count: 11, first_seen: ago(60 * 24 * 9), last_seen: ago(90), suggested_matches: [{ canonical_symptom: "chest_pain", similarity_score: 0.74, reference_phrase: "chest pressure" }] },
  { phrase: "tired all the time", occurrence_count: 8, first_seen: ago(60 * 24 * 12), last_seen: ago(300), suggested_matches: [{ canonical_symptom: "fatigue", similarity_score: 0.81, reference_phrase: "tiredness" }] },
  { phrase: "pins and needles feet", occurrence_count: 5, first_seen: ago(60 * 24 * 4), last_seen: ago(1200), suggested_matches: [{ canonical_symptom: "numbness", similarity_score: 0.58, reference_phrase: "numb feet" }] },
  { phrase: "seeing spots", occurrence_count: 3, first_seen: ago(60 * 24 * 2), last_seen: ago(2400), suggested_matches: [] },
];

// ---------- telemetry ----------
export const telemetry: LlmTelemetry = {
  configured_default: "groq", cache_backend: "in_memory", rate_limit_events: 7,
  providers: [
    { provider: "groq", model: "llama-3.3-70b-versatile", requests: 1840, errors: 41, p50_ms: 820, p95_ms: 2100, p99_ms: 3400, tokens_in: 912_000, tokens_out: 301_000 },
    { provider: "gemini", model: "gemini-flash", requests: 96, errors: 3, p50_ms: 1100, p95_ms: 2600, p99_ms: 4100, tokens_in: 44_000, tokens_out: 15_000 },
    { provider: "ollama", model: "qwen3:8b (local)", requests: 12, errors: 0, p50_ms: 3900, p95_ms: 7200, p99_ms: 9000, tokens_in: null, tokens_out: null },
    { provider: "mock", model: "deterministic", requests: 0, errors: 0, p50_ms: 1, p95_ms: 2, p99_ms: 3, tokens_in: null, tokens_out: null },
  ],
  latency_series: Array.from({ length: 24 }, (_, i) => ({ t: `${String(i).padStart(2, "0")}:00`, p50: Math.round(700 + rnd() * 300), p95: Math.round(1800 + rnd() * 900) })),
  fallback_events: [
    { t: ago(35), from: "groq", to: "gemini", reason: "rate_limited (429)" },
    { t: ago(310), from: "groq", to: "gemini", reason: "timeout after 30s" },
    { t: ago(1100), from: "groq", to: "gemini", reason: "rate_limited (429)" },
  ],
};

// ---------- audit logs (mutations append here) ----------
export const auditLogs: AdminAuditLog[] = [
  { id: uuid(), created_at: ago(380), admin_ref: "adm_a91c", action: "doctor.verify", target_type: "doctor", target_id: doctors[2].id, outcome: "success", detail: "Verified against hospital directory" },
  { id: uuid(), created_at: ago(900), admin_ref: "adm_a91c", action: "cache.flush", target_type: "cache", target_id: "reasoning:", outcome: "success", detail: "Flushed 42 keys" },
  { id: uuid(), created_at: ago(2000), admin_ref: "adm_f20e", action: "user.deactivate", target_type: "user", target_id: users[4].id, outcome: "success", detail: "Spam account" },
];

// ---------- parallel ----------
export const parallel: ParallelOverview = {
  celery_configured: false, mpi_configured: false, workers: [], tasks: [], edges: [],
  langgraph_branches: [{ name: "symptom_node", duration_ms: 910 }, { name: "medical_history_node", duration_ms: 780 }, { name: "laboratory_node", duration_ms: 1040 }, { name: "risk_prediction_node", duration_ms: 620 }, { name: "consensus chain", duration_ms: 140 }],
  throughput_series: Array.from({ length: 12 }, (_, i) => ({ t: `${i * 5}m`, parallel_ms: Math.round(1600 + rnd() * 300), sequential_ms: Math.round(3600 + rnd() * 500), throughput: Math.round(8 + rnd() * 6) })),
};

export const stuckSessions = [uuid(), uuid()];
export const sparkline = Array.from({ length: 24 }, (_, i) => ({ t: `${String(i).padStart(2, "0")}:00`, requests: Math.round(60 + rnd() * 120), errors: Math.round(rnd() * 6) }));
export const newId = uuid;
