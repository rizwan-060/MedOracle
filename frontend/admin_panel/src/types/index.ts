// TypeScript DTOs aligned with backend Pydantic schemas / SQLAlchemy models.
// Items marked "PROPOSED" come from the Admin Panel spec (sections 14-15) and do not exist on the backend yet.

export type RuntimeEnv = "development" | "staging" | "production";
export type ServiceStatus = "healthy" | "degraded" | "down" | "unknown";

// ---------- Auth (existing: schemas/auth.py; role/is_admin is a PROPOSED extension) ----------
export interface Token {
  access_token: string;
  refresh_token: string;
  token_type: string;
  expires_in: number;
}
export interface AdminUser {
  id: string;
  email: string;
  full_name?: string | null;
  is_active: boolean;
  is_verified: boolean;
  is_admin?: boolean; // PROPOSED
  role?: string | null; // PROPOSED
  created_at: string;
  updated_at: string;
}

// ---------- Generic ----------
export interface Paginated<T> { items: T[]; total: number; limit: number; offset: number }
export interface AuditedResult { audit_id: string }

// ---------- Module 1: Overview (PROPOSED GET /admin/overview) ----------
export interface OverviewMetrics {
  api_status: ServiceStatus;
  db_status: ServiceStatus;
  redis_status: ServiceStatus;
  celery_workers: { online: number; total: number } | null; // null => Step 15.2 not deployed
  active_sessions: number;
  stuck_sessions: number;
  flagged_sessions: number;
  llm_error_rate: number; // 0..1
  llm_fallback_rate: number; // 0..1
  agent_summary: { agent: string; runs: number; avg_confidence: number; failures: number }[];
  request_series: { t: string; requests: number; errors: number }[];
  recent_audit: AdminAuditLog[];
  app_version: string;
  environment: RuntimeEnv;
}

// ---------- Module 2: System health (PROPOSED) ----------
export interface DbHealth {
  connected: boolean;
  alembic_head: string;
  expected_head: string;
  is_at_head: boolean;
  stuck_session_count: number;
  orphan_records_summary: { table: string; orphans: number }[];
  stale_graph_count: number;
}
export interface CacheHealth {
  backend: "redis" | "in_memory";
  healthy: boolean;
  hits: number;
  misses: number;
  key_count: number;
  prefixes: string[];
}
export interface RepairRequest { timeout_minutes: number; dry_run: boolean }
export interface RepairResult extends AuditedResult { recovered_count: number; session_ids: string[]; dry_run: boolean }
export interface FlushResult extends AuditedResult { flushed: number; backend: string }

// ---------- Module 3: Users (PROPOSED; fields mirror UserResponse) ----------
export interface AdminUserRow {
  id: string;
  contact_masked: string;
  is_active: boolean;
  is_verified: boolean;
  created_at: string;
  updated_at: string;
  assessment_count: number;
}

// ---------- Module 4: Doctors (models.Doctor) ----------
export interface Doctor {
  id: string;
  name: string;
  specialty: string;
  sub_specialty: string | null;
  qualification?: string | null;
  hospital_clinic: string;
  city: string;
  area: string;
  latitude: number | null;
  longitude: number | null;
  rating: number;
  rating_count: number;
  consultation_fee?: number | null;
  is_available: boolean;
  is_verified: boolean;
  is_synthetic: boolean;
  is_active: boolean;
  record_source: string;
  last_verified_at: string | null;
}
export interface DoctorImportRowError { row: number; message: string }
export interface DoctorImportResult extends AuditedResult { imported: number; rejected: number; errors: DoctorImportRowError[] }

// ---------- Module 5: Clinical audit (models.AnalysisSession / AgentOutput / DebateEventRecord) ----------
export type FlagReason = "minority_dissent" | "unresolved_divergence" | "high_epistemic_doubt" | "safety_override";
export interface FlaggedSession {
  session_id: string;
  patient_ref: string; // pseudonymous - never name/email
  status: string;
  urgency_level: string | null;
  consensus_score: number | null;
  epistemic_doubt_score: number;
  debate_rounds_count: number;
  has_minority_dissent: boolean;
  flags: FlagReason[];
  created_at: string;
}
export interface AgentOutputDto {
  id: string;
  agent_role: string;
  round_number: number | null;
  findings: string;
  confidence: number; // 0..100
  evidence: string[];
  challenges: string[];
  reasoning_chain: string[];
}
export interface DebateEventDto {
  sequence_number: number;
  event_type: string;
  agent_role: string | null;
  target_agent_role: string | null;
  round_number: number | null;
  status: string;
  summary: string;
  created_at: string;
}
export interface GraphNodeDto {
  id: string; label: string; type: string; confidence?: number | null;
  agent_role?: string | null; summary?: string | null; status?: string | null;
}
export interface GraphEdgeDto { id?: string | null; source: string; target: string; relation_type: string; label?: string | null; weight?: number | null }
export interface ReasoningGraphDto {
  schema_version: string; graph_status: string; nodes: GraphNodeDto[]; edges: GraphEdgeDto[];
  narrative_summary?: string | null; epistemic_doubt_score?: number | null;
}
export interface SafetyWarning { condition_name: string; level: "emergent" | "urgent" | "warning" }
export interface SessionAudit {
  session_id: string;
  patient_ref: string;
  agent_outputs: AgentOutputDto[];
  debate_events: DebateEventDto[];
  reasoning_graph: ReasoningGraphDto | null;
  consensus_verdict: { overall_outcome: string; summary: string; safety_warnings: SafetyWarning[] } | null;
}

// ---------- Module 6: Forecasting ----------
export interface CalibrationPoint { horizon_days: 30 | 180 | 365; predicted_mean: number; observed_rate: number; n: number }
export interface DriftPoint { month: string; horizon_days: 30 | 180 | 365; brier: number }
export interface ForecastRow {
  id: string; patient_ref: string; disease_domain: string; overall_direction: string;
  current_risk_percent: number | null; epistemic_doubt_score: number; model_version: string;
  horizons: { horizon_days: number; risk_percent: number; lower: number; upper: number }[];
  has_observation: boolean; created_at: string;
}
export interface CounterfactualRow {
  id: string; patient_ref: string; status: string; interventions: string[];
  unsupported_interventions: string[]; provenance: string; is_clinically_validated: false;
  epistemic_doubt_score: number; created_at: string;
}
/** PROPOSED GET /admin/trajectory/calibration */
export interface TrajectoryCalibration { calibration: CalibrationPoint[]; drift: DriftPoint[]; forecasts: ForecastRow[] }
/** PROPOSED GET /admin/counterfactuals/summary */
export interface CounterfactualSummary { counterfactuals: CounterfactualRow[]; unsupported_intervention_counts: { intervention: string; count: number }[] }

// ---------- Module 7: ML & ontology ----------
export interface TrainedModelDto {
  id: string; name: string; version: string; target_disease: string; algorithm: string;
  dataset_source: string; metrics: Record<string, number>; is_active: boolean; created_at: string;
}
export interface FeedbackDto { id: string; target: string; label: string; status: "pending" | "reviewed"; created_at: string }
/** Existing GET /nlp/ontology */
export interface OntologyOverview {
  total_canonical_symptoms: number; canonical_symptoms: string[];
  total_synonyms: number; total_dynamic_synonyms: number; dynamic_synonyms: Record<string, string>;
}
/** Existing GET /nlp/unmapped-phrases */
export interface SuggestedMatch { canonical_symptom: string; similarity_score: number; reference_phrase: string }
export interface UnmappedPhraseItem { phrase: string; occurrence_count: number; first_seen: string; last_seen: string; suggested_matches: SuggestedMatch[] }
export interface UnmappedPhrasesResponse { total_unmapped: number; unmapped_phrases: UnmappedPhraseItem[] }
/** Existing POST /nlp/expand-ontology */
export interface ExpandOntologyRequest { phrase: string; canonical_symptom: string; clinical_notes?: string }

// ---------- Module 8: Telemetry & audit logs ----------
export interface LlmTelemetry {
  providers: { provider: string; model: string; requests: number; errors: number; p50_ms: number; p95_ms: number; p99_ms: number; tokens_in: number | null; tokens_out: number | null }[];
  latency_series: { t: string; p50: number; p95: number }[];
  fallback_events: { t: string; from: string; to: string; reason: string }[];
  rate_limit_events: number;
  configured_default: string;
  cache_backend: string;
}
export interface AdminAuditLog {
  id: string; created_at: string; admin_ref: string; action: string; target_type: string; target_id: string | null; outcome: "success" | "failure"; detail: string;
}

// ---------- Module 9: Parallel / distributed ----------
export type WorkerStatus = "online" | "offline" | "busy" | "idle" | "failed";
export type RuntimeType = "langgraph" | "celery" | "mpi4py";
export interface WorkerNode {
  worker_id: string; runtime_type: RuntimeType; role: string; status: WorkerStatus;
  cpu_pct: number | null; memory_mb: number | null; last_heartbeat: string | null; active_tasks: number;
  retries: number; failures: number;
}
export interface TaskNode { id: string; label: string; worker_id: string | null; status: "pending" | "running" | "completed" | "failed" | "retried"; duration_ms: number | null }
export interface TaskEdge { source: string; target: string }
export interface ParallelJobTask {
  task_id: string;
  label: string;
  worker_id: string | null;
  status: "pending" | "running" | "completed" | "failed" | "retried";
  duration_ms: number | null;
  retries: number;
  error?: string | null;
}
export interface ParallelJobSummary {
  job_id: string;
  label: string;
  runtime_type: RuntimeType;
  status: "pending" | "running" | "completed" | "failed" | "retried";
  started_at: string | null;
  retries: number;
  failures: number;
}
export interface ParallelJobDetail extends ParallelJobSummary {
  tasks: ParallelJobTask[];
  edges: TaskEdge[];
}
export interface ParallelOverview {
  celery_configured: boolean; mpi_configured: boolean;
  workers: WorkerNode[]; tasks: TaskNode[]; edges: TaskEdge[];
  jobs?: ParallelJobSummary[];
  throughput_series: { t: string; parallel_ms: number; sequential_ms: number; throughput: number }[];
  langgraph_branches: { name: string; duration_ms: number }[];
}
