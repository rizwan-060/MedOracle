// Typed endpoint functions aligned with backend/app/api/v1/admin.py (Step 16).
import { api, ApiError } from "@/lib/apiClient";
import type {
  AdminAuditLog, AdminUser, AdminUserRow, CacheHealth, CounterfactualSummary, DbHealth, Doctor, DoctorImportResult,
  ExpandOntologyRequest, FeedbackDto, FlaggedSession, FlagReason, FlushResult, LlmTelemetry, OntologyOverview,
  OverviewMetrics, Paginated, ParallelJobDetail, ParallelOverview, RepairRequest, RepairResult, RuntimeEnv,
  ServiceStatus, SessionAudit, Token, TrainedModelDto, TrajectoryCalibration, UnmappedPhrasesResponse, WorkerNode,
} from "@/types";
import type { DoctorEditForm, DoctorImportRow } from "@/lib/schemas";

type Q = Record<string, string | number | boolean | undefined | null>;
type AnyRec = Record<string, any>;

function mapAuditLog(raw: AnyRec): AdminAuditLog {
  const details = raw.details && typeof raw.details === "object" ? JSON.stringify(raw.details) : String(raw.detail ?? "");
  return {
    id: String(raw.id),
    created_at: String(raw.created_at),
    admin_ref: String(raw.admin_ref ?? raw.admin_user_id ?? "admin"),
    action: String(raw.action),
    target_type: String(raw.target_type ?? ""),
    target_id: raw.target_id ?? null,
    outcome: raw.outcome === "failure" ? "failure" : "success",
    detail: details,
  };
}

function toServiceStatus(v: unknown): ServiceStatus {
  if (v === "healthy" || v === "degraded" || v === "down") return v;
  if (v === "online" || v === "connected") return "healthy";
  if (v === "offline" || v === "unreachable") return "down";
  return "unknown";
}

function mapDbHealth(raw: AnyRec): DbHealth {
  const summary = (raw.integrity_summary ?? {}) as Record<string, number>;
  const orphans = Object.entries(summary)
    .filter(([k]) => k !== "total_anomalies")
    .map(([table, orphansCount]) => ({ table, orphans: Number(orphansCount ?? 0) }));
  return {
    connected: Boolean(raw.db_connected ?? raw.connected),
    alembic_head: String(raw.alembic_current_revision ?? raw.alembic_head ?? "unknown"),
    expected_head: String(raw.alembic_head_revision ?? raw.expected_head ?? "unknown"),
    is_at_head: Boolean(raw.alembic_up_to_date ?? raw.is_at_head),
    stuck_session_count: Number(raw.stuck_sessions_count ?? raw.stuck_session_count ?? 0),
    orphan_records_summary: raw.orphan_records_summary ?? orphans,
    stale_graph_count: Number(summary.sessions_with_stale_graph_hash ?? raw.stale_graph_count ?? 0),
  };
}

function mapCacheHealth(raw: AnyRec): CacheHealth {
  const cs = (raw.cache_stats ?? raw) as AnyRec;
  const rsh = (raw.redis_store_health ?? {}) as AnyRec;
  const backendRaw = String(cs.backend ?? "in_memory").toLowerCase();
  return {
    backend: backendRaw.includes("redis") ? "redis" : "in_memory",
    healthy: Boolean(rsh.healthy ?? cs.healthy ?? true),
    hits: Number(cs.hits ?? 0),
    misses: Number(cs.misses ?? 0),
    key_count: Number(cs.key_count ?? cs.size ?? 0),
    prefixes: Array.isArray(cs.prefixes) ? cs.prefixes : [],
  };
}

export const authApi = {
  login: (email: string, password: string) => api.post<Token>("/auth/login", { email, username: email, password }),
  me: () => api.get<AdminUser>("/auth/me"),
};

export const adminApi = {
  overview: async (): Promise<OverviewMetrics> => {
    const d = await api.get<AnyRec>("/admin/overview");
    const celeryOnline = d.celery_status === "healthy" || d.celery_status === "online";
    return {
      api_status: toServiceStatus(d.api_status),
      db_status: toServiceStatus(d.db_status),
      redis_status: toServiceStatus(d.redis_status),
      celery_workers: d.celery_workers !== undefined ? d.celery_workers : celeryOnline ? { online: 1, total: 1 } : null,
      active_sessions: Number(d.active_sessions ?? 0),
      stuck_sessions: Number(d.stuck_sessions ?? 0),
      flagged_sessions: Number(d.flagged_sessions ?? 0),
      llm_error_rate: Number(d.llm_error_rate ?? 0),
      llm_fallback_rate: Number(d.llm_fallback_rate ?? 0),
      agent_summary: Array.isArray(d.agent_summary) ? d.agent_summary : [],
      request_series: Array.isArray(d.request_series) ? d.request_series : [],
      recent_audit: Array.isArray(d.recent_audit)
        ? d.recent_audit.map(mapAuditLog)
        : Array.isArray(d.recent_audit_logs)
          ? d.recent_audit_logs.map(mapAuditLog)
          : [],
      app_version: String(d.app_version ?? "0.1.0"),
      environment: (d.environment ?? "development") as RuntimeEnv,
    };
  },

  dbHealth: async (): Promise<DbHealth> => mapDbHealth(await api.get<AnyRec>("/admin/health/db")),
  cacheHealth: async (): Promise<CacheHealth> => mapCacheHealth(await api.get<AnyRec>("/admin/health/db")),
  integrityScan: async () => {
    const raw = await api.get<AnyRec>("/admin/health/db");
    const summary = (raw.integrity_summary ?? {}) as Record<string, number>;
    return {
      audit_id: "live-db-scan",
      checked_tables: Math.max(1, Object.keys(summary).length - 1),
      issues_found: Number(summary.total_anomalies ?? 0),
    };
  },
  repairSessions: async (b: RepairRequest): Promise<RepairResult> => {
    const r = await api.post<AnyRec>("/admin/db/repair-sessions", { ...b, invalidate_stale_hashes: true });
    return {
      audit_id: String(r.audit_log_id ?? r.audit_id ?? ""),
      recovered_count: Number(r.repaired_count ?? r.recovered_count ?? 0),
      session_ids: Array.isArray(r.repaired_session_ids) ? r.repaired_session_ids : (r.session_ids ?? []),
      dry_run: Boolean(r.dry_run),
    };
  },
  invalidateStaleGraphs: async () => {
    const r = await api.post<AnyRec>("/admin/db/repair-sessions", {
      timeout_minutes: 10080,
      dry_run: false,
      invalidate_stale_hashes: true,
    });
    return {
      audit_id: String(r.audit_log_id ?? r.audit_id ?? ""),
      invalidated: Number(r.stale_hashes_invalidated ?? r.invalidated ?? 0),
    };
  },
  flushCache: async (prefix?: string): Promise<FlushResult> => {
    const r = await api.post<AnyRec>("/admin/cache/flush", prefix ? { prefix } : {});
    return {
      audit_id: String(r.audit_log_id ?? r.audit_id ?? ""),
      flushed: Number(r.keys_deleted ?? r.flushed ?? 0),
      backend: String(r.backend ?? "in_memory"),
    };
  },

  users: async (q: Q): Promise<Paginated<AdminUserRow>> => {
    const r = await api.get<Paginated<AnyRec>>("/admin/users", q);
    return {
      ...r,
      items: r.items.map((u) => ({
        id: String(u.id),
        contact_masked: String(u.contact_masked ?? u.email ?? u.id),
        is_active: Boolean(u.is_active),
        is_verified: Boolean(u.is_verified),
        created_at: String(u.created_at),
        updated_at: String(u.updated_at),
        assessment_count: Number(u.assessment_count ?? 0),
      })),
    };
  },
  updateUser: async (id: string, b: { is_active?: boolean; is_verified?: boolean }): Promise<AdminUserRow> => {
    const u = await api.patch<AnyRec>(`/admin/users/${id}`, b);
    return {
      id: String(u.id),
      contact_masked: String(u.contact_masked ?? u.email ?? u.id),
      is_active: Boolean(u.is_active),
      is_verified: Boolean(u.is_verified),
      created_at: String(u.created_at),
      updated_at: String(u.updated_at),
      assessment_count: Number(u.assessment_count ?? 0),
    };
  },

  doctors: (q: Q) => api.get<Paginated<Doctor>>("/admin/doctors", q),
  editDoctor: (id: string, b: Partial<DoctorEditForm>) =>
    api.patch<Doctor>(`/admin/doctors/${id}/verify`, {
      specialty: b.specialty,
      hospital_clinic: b.hospital_clinic,
      city: b.city,
      area: b.area,
      latitude: b.latitude ?? undefined,
      longitude: b.longitude ?? undefined,
    }),
  verifyDoctor: (id: string, b: { is_verified: boolean; is_active?: boolean }) =>
    api.patch<Doctor>(`/admin/doctors/${id}/verify`, b),
  purgeSynthetic: async (reason: string) => {
    const r = await api.delete<AnyRec>("/admin/doctors/synthetic", { reason });
    return {
      purged: Number(r.deleted_count ?? r.purged ?? 0),
      audit_id: String(r.audit_log_id ?? r.audit_id ?? ""),
    };
  },
  importDoctors: async (rows: DoctorImportRow[]): Promise<DoctorImportResult> => {
    const r = await api.post<AnyRec>("/admin/doctors/import", { doctors: rows });
    return {
      audit_id: String(r.audit_log_id ?? r.audit_id ?? ""),
      imported: Number(r.imported ?? (Number(r.inserted ?? 0) + Number(r.updated ?? 0))),
      rejected: Number(r.rejected ?? r.failed ?? 0),
      errors: Array.isArray(r.errors)
        ? r.errors.map((e: AnyRec) => ({
            row: Number(e.row ?? Number(e.index ?? 0) + 1),
            message: String(e.message ?? e.error ?? "Invalid row"),
          }))
        : [],
    };
  },

  flaggedSessions: async (q: Q): Promise<Paginated<FlaggedSession>> => {
    const mappedQ: Q = { ...q, reason: q.reason ?? q.flag };
    delete mappedQ.flag;
    const r = await api.get<Paginated<AnyRec>>("/admin/sessions/flagged", mappedQ);
    return {
      ...r,
      items: r.items.map((s) => ({
        session_id: String(s.session_id),
        patient_ref: String(s.patient_ref),
        status: String(s.status),
        urgency_level: s.urgency_level ?? null,
        consensus_score: s.consensus_score ?? null,
        epistemic_doubt_score: Number(s.epistemic_doubt_score ?? 0),
        debate_rounds_count: Number(s.debate_rounds_count ?? 0),
        has_minority_dissent: Boolean(s.has_minority_dissent),
        flags: (Array.isArray(s.flags) ? s.flags : Array.isArray(s.flag_reasons) ? s.flag_reasons : []) as FlagReason[],
        created_at: String(s.created_at),
      })),
    };
  },
  sessionAudit: async (id: string): Promise<SessionAudit> => {
    const r = await api.get<AnyRec>(`/admin/sessions/${id}/audit`);
    return {
      session_id: String(r.session_id),
      patient_ref: String(r.patient_ref),
      agent_outputs: Array.isArray(r.agent_outputs) ? r.agent_outputs : [],
      debate_events: Array.isArray(r.debate_events)
        ? r.debate_events.map((e: AnyRec) => ({
            sequence_number: Number(e.sequence_number),
            event_type: String(e.event_type),
            agent_role: e.agent_role ?? null,
            target_agent_role: e.target_agent_role ?? null,
            round_number: e.round_number ?? null,
            status: String(e.status ?? "completed"),
            summary: String(e.summary ?? (e.payload ? JSON.stringify(e.payload) : e.event_type)),
            created_at: String(e.created_at),
          }))
        : [],
      reasoning_graph: r.reasoning_graph ?? null,
      consensus_verdict: r.consensus_verdict
        ? {
            overall_outcome: String(r.consensus_verdict.overall_outcome ?? r.consensus_verdict.overall_urgency ?? "assessed"),
            summary: String(r.consensus_verdict.summary ?? ""),
            safety_warnings: Array.isArray(r.consensus_verdict.safety_warnings) ? r.consensus_verdict.safety_warnings : [],
          }
        : null,
    };
  },

  trajectory: async (): Promise<TrajectoryCalibration> => {
    const r = await api.get<AnyRec>("/admin/trajectory/calibration");
    return {
      calibration: Array.isArray(r.calibration) ? r.calibration : [],
      drift: Array.isArray(r.drift) ? r.drift : [],
      forecasts: Array.isArray(r.forecasts) ? r.forecasts : [],
    };
  },
  counterfactuals: async (): Promise<CounterfactualSummary> => {
    const r = await api.get<AnyRec>("/admin/counterfactuals/summary");
    const uic = r.unsupported_intervention_counts;
    return {
      counterfactuals: Array.isArray(r.counterfactuals) ? r.counterfactuals : [],
      unsupported_intervention_counts: Array.isArray(uic)
        ? uic
        : uic && typeof uic === "object"
          ? Object.entries(uic).map(([intervention, count]) => ({ intervention, count: Number(count) }))
          : [],
    };
  },

  mlModels: async (): Promise<TrainedModelDto[]> => {
    const r = await api.get<AnyRec>("/admin/ml/models");
    return Array.isArray(r) ? r : Array.isArray(r.models) ? r.models : [];
  },
  mlFeedback: async (): Promise<FeedbackDto[]> => {
    const r = await api.get<AnyRec>("/admin/ml/models");
    const q = Array.isArray(r.feedback_queue) ? r.feedback_queue : [];
    return q.map((f: AnyRec) => ({
      id: String(f.id),
      target: String(f.target ?? f.target_disease ?? "unknown"),
      label: String(f.label ?? f.ground_truth_label ?? ""),
      status: f.status ?? (f.is_used_for_retraining ? "reviewed" : "pending"),
      created_at: String(f.created_at),
    }));
  },
  retrain: async (target: string) => {
    const r = await api.post<AnyRec>("/admin/ml/retrain", { target_disease: target });
    return { audit_id: String(r.audit_log_id ?? r.audit_id ?? "") };
  },
  ontology: () => api.get<OntologyOverview>("/nlp/ontology"),
  unmapped: () => api.get<UnmappedPhrasesResponse>("/nlp/unmapped-phrases", { limit: 50 }),
  approveMapping: (b: ExpandOntologyRequest) => api.post<unknown>("/nlp/expand-ontology", b),
  rejectPhrase: (phrase: string) => api.post<unknown>("/admin/nlp/synonyms/approve", { phrase, action: "reject" }),

  llmTelemetry: async (): Promise<LlmTelemetry> => {
    const r = await api.get<AnyRec>("/admin/telemetry/llm");
    const providersList = Array.isArray(r.providers)
      ? r.providers
      : Object.entries((r.providers ?? {}) as Record<string, AnyRec>).map(([provider, p]) => ({
          provider,
          model: String(p.model ?? "-"),
          requests: Number(p.requests ?? 0),
          errors: Number(p.errors ?? 0),
          p50_ms: Number(p.p50_ms ?? p.avg_latency_ms ?? 0),
          p95_ms: Number(p.p95_ms ?? p.avg_latency_ms ?? 0),
          p99_ms: Number(p.p99_ms ?? p.avg_latency_ms ?? 0),
          tokens_in: p.tokens_in ?? p.total_tokens ?? null,
          tokens_out: p.tokens_out ?? null,
        }));
    return {
      providers: providersList,
      latency_series: Array.isArray(r.latency_series) ? r.latency_series : [],
      fallback_events: Array.isArray(r.fallback_events) ? r.fallback_events : [],
      rate_limit_events: Number(r.rate_limit_events ?? r.rate_limit_count ?? 0),
      configured_default: String(r.configured_default ?? "mock"),
      cache_backend: String(r.cache_backend ?? "in_memory"),
    };
  },
  auditLogs: async (q: Q): Promise<Paginated<AdminAuditLog>> => {
    const r = await api.get<Paginated<AnyRec>>("/admin/audit-logs", q);
    return { ...r, items: r.items.map(mapAuditLog) };
  },
  workers: async (): Promise<ParallelOverview> => {
    const r = await api.get<AnyRec>("/admin/workers");
    const celeryHealth = (r.celery_health ?? {}) as AnyRec;
    const workers: WorkerNode[] = Array.isArray(r.workers)
      ? r.workers.map((w: AnyRec) => ({
          worker_id: String(w.worker_id),
          runtime_type: w.runtime_type ?? "langgraph",
          role: String(w.role ?? w.metadata?.role ?? "worker"),
          status: w.status ?? "online",
          cpu_pct: w.cpu_pct ?? null,
          memory_mb: w.memory_mb ?? null,
          last_heartbeat: w.last_heartbeat ?? null,
          active_tasks: Number(w.active_tasks ?? 0),
          retries: Number(w.retries ?? 0),
          failures: Number(w.failures ?? 0),
        }))
      : [];
    return {
      celery_configured: Boolean(r.celery_configured ?? celeryHealth.broker_configured ?? false),
      mpi_configured: Boolean(r.mpi_configured ?? r.mpi4py_configured ?? false),
      workers,
      tasks: Array.isArray(r.tasks) ? r.tasks : [],
      edges: Array.isArray(r.edges) ? r.edges : [],
      jobs: Array.isArray(r.jobs) ? r.jobs : [],
      throughput_series: Array.isArray(r.throughput_series) ? r.throughput_series : [],
      langgraph_branches: Array.isArray(r.langgraph_branches) ? r.langgraph_branches : [],
    };
  },
  workerJob: async (jobId: string): Promise<ParallelJobDetail> => {
    const r = await api.get<AnyRec>(`/admin/workers/jobs/${encodeURIComponent(jobId)}`);
    const tasks = Array.isArray(r.tasks)
      ? r.tasks
      : Array.isArray(r.nodes)
        ? r.nodes.map((n: AnyRec) => ({
            task_id: String(n.id),
            label: String(n.data?.label ?? n.id),
            worker_id: n.data?.worker_id ?? null,
            status: n.data?.status ?? "completed",
            duration_ms: n.data?.details?.duration_ms ?? null,
            retries: Number(n.data?.details?.retries ?? 0),
            error: n.data?.details?.error ?? null,
          }))
        : [];
    return {
      job_id: String(r.job_id),
      label: String(r.label ?? r.current_phase ?? r.job_id),
      runtime_type: r.runtime_type ?? "langgraph",
      status: r.status ?? "completed",
      started_at: r.started_at ?? r.created_at ?? null,
      retries: Number(r.retries ?? 0),
      failures: Number(r.failures ?? 0),
      tasks,
      edges: Array.isArray(r.edges) ? r.edges : [],
    };
  },
};

/** True when the backend has not implemented an endpoint yet (404/405/501) - UI shows a "requires backend extension" state. */
export const isNotImplemented = (e: unknown): boolean => e instanceof ApiError && [404, 405, 501].includes(e.status);
export const errorMessage = (e: unknown): string => (e instanceof Error ? e.message : "Unexpected error");
