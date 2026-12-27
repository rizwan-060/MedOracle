// Typed endpoint functions. Paths are relative to /api/v1. Items marked PROPOSED do not exist on the backend yet.
import { api, ApiError } from "@/lib/apiClient";
import type {
  AdminAuditLog, AdminUser, AdminUserRow, CacheHealth, CounterfactualSummary, DbHealth, Doctor, DoctorImportResult,
  ExpandOntologyRequest, FeedbackDto, FlaggedSession, FlushResult, LlmTelemetry, OntologyOverview, OverviewMetrics,
  Paginated, ParallelJobDetail, ParallelOverview, RepairRequest, RepairResult, SessionAudit, Token, TrainedModelDto, TrajectoryCalibration,
  UnmappedPhrasesResponse,
} from "@/types";
import type { DoctorEditForm, DoctorImportRow } from "@/lib/schemas";

type Q = Record<string, string | number | boolean | undefined | null>;

export const authApi = {
  login: (email: string, password: string) => api.post<Token>("/auth/login", { email, username: email, password }),
  me: () => api.get<AdminUser>("/auth/me"),
};
export const adminApi = {
  overview: () => api.get<OverviewMetrics>("/admin/overview"),
  dbHealth: () => api.get<DbHealth>("/admin/health/db"),
  cacheHealth: () => api.get<CacheHealth>("/admin/health/cache"),
  integrityScan: () => api.post<{ audit_id: string; checked_tables: number; issues_found: number }>("/admin/db/integrity-scan"),
  repairSessions: (b: RepairRequest) => api.post<RepairResult>("/admin/db/repair-sessions", b),
  invalidateStaleGraphs: () => api.post<{ audit_id: string; invalidated: number }>("/admin/db/invalidate-stale-graphs"),
  flushCache: (prefix?: string) => api.post<FlushResult>("/admin/cache/flush", prefix ? { prefix } : {}),

  users: (q: Q) => api.get<Paginated<AdminUserRow>>("/admin/users", q),
  updateUser: (id: string, b: { is_active?: boolean; is_verified?: boolean }) => api.patch<AdminUserRow>(`/admin/users/${id}`, b),

  doctors: (q: Q) => api.get<Paginated<Doctor>>("/admin/doctors", q),
  editDoctor: (id: string, b: Partial<DoctorEditForm>) => api.patch<Doctor>(`/admin/doctors/${id}`, b),
  verifyDoctor: (id: string, b: { is_verified: boolean; is_active?: boolean }) => api.patch<Doctor>(`/admin/doctors/${id}/verify`, b),
  purgeSynthetic: (reason: string) => api.delete<{ purged: number; audit_id: string }>("/admin/doctors/synthetic", { reason }),
  importDoctors: (rows: DoctorImportRow[]) => api.post<DoctorImportResult>("/admin/doctors/import", { rows }),

  flaggedSessions: (q: Q) => api.get<Paginated<FlaggedSession>>("/admin/sessions/flagged", q),
  sessionAudit: (id: string) => api.get<SessionAudit>(`/admin/sessions/${id}/audit`),

  trajectory: () => api.get<TrajectoryCalibration>("/admin/trajectory/calibration"),
  counterfactuals: () => api.get<CounterfactualSummary>("/admin/counterfactuals/summary"),

  mlModels: () => api.get<TrainedModelDto[]>("/admin/ml/models"),
  mlFeedback: () => api.get<FeedbackDto[]>("/admin/ml/feedback"),
  retrain: (target: string) => api.post<{ audit_id: string }>("/admin/ml/retrain", { target }),
  ontology: () => api.get<OntologyOverview>("/nlp/ontology"), // existing
  unmapped: () => api.get<UnmappedPhrasesResponse>("/nlp/unmapped-phrases", { limit: 50 }), // existing
  approveMapping: (b: ExpandOntologyRequest) => api.post<unknown>("/nlp/expand-ontology", b), // existing
  rejectPhrase: (phrase: string) => api.post<unknown>("/admin/nlp/reject-phrase", { phrase }),

  llmTelemetry: () => api.get<LlmTelemetry>("/admin/telemetry/llm"),
  auditLogs: (q: Q) => api.get<Paginated<AdminAuditLog>>("/admin/audit-logs", q),
  workers: () => api.get<ParallelOverview>("/admin/workers"),
  workerJob: (jobId: string) => api.get<ParallelJobDetail>(`/admin/workers/jobs/${encodeURIComponent(jobId)}`),
};

/** True when the backend has not implemented an endpoint yet (404/405/501) - UI shows a "requires backend extension" state. */
export const isNotImplemented = (e: unknown): boolean => e instanceof ApiError && [404, 405, 501].includes(e.status);
export const errorMessage = (e: unknown): string => (e instanceof Error ? e.message : "Unexpected error");
