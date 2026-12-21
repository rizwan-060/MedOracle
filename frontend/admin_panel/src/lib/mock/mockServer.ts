// In-memory stand-in for the (not yet built) /api/v1/admin/* backend. DEV / DEMO ONLY (VITE_USE_MOCKS=true).
import * as D from "@/lib/mock/mockData";
import type { RequestOptions } from "@/lib/apiClient";
import { ApiError } from "@/lib/apiError";
import type {
  AdminAuditLog, AdminUser, CacheHealth, DbHealth, Doctor, DoctorImportResult, FlushResult, OverviewMetrics,
  Paginated, RepairResult, Token,
} from "@/types";

type Method = "GET" | "POST" | "PATCH" | "PUT" | "DELETE";
const MOCK_ADMIN = { email: "admin@medoracle.local", password: "admin123", id: "adm_a91c0000" };
const MOCK_PATIENT = { email: "patient@example.com", password: "patient123", id: "usr_patient01" };

class MockHttpError extends Error { status: number; constructor(status: number, message: string) { super(message); this.status = status; } }
const wait = (ms: number) => new Promise((r) => setTimeout(r, ms));
const clone = <T,>(v: T): T => JSON.parse(JSON.stringify(v)) as T;

const state = {
  cache: { backend: "in_memory", healthy: true, hits: 18_432, misses: 2_190, key_count: 312, prefixes: ["llm:", "reasoning:", "ml:", "session:", "ontology:"] } as CacheHealth,
  stuck: [...D.stuckSessions],
  staleGraphs: 3,
};

function audit(action: string, targetType: string, targetId: string | null, detail: string, outcome: AdminAuditLog["outcome"] = "success"): string {
  const id = D.newId();
  D.auditLogs.unshift({ id, created_at: new Date().toISOString(), admin_ref: "adm_a91c", action, target_type: targetType, target_id: targetId, outcome, detail });
  return id;
}
function paginate<T>(rows: T[], q: RequestOptions["query"]): Paginated<T> {
  const limit = Number(q?.limit ?? 10), offset = Number(q?.offset ?? 0);
  return { items: rows.slice(offset, offset + limit), total: rows.length, limit, offset };
}
const bool = (v: unknown) => (v === "true" ? true : v === "false" ? false : undefined);
function requireAdminToken(token: string | null) {
  if (token !== "mock-admin-access") throw new MockHttpError(token ? 403 : 401, token ? "Admin privileges required." : "Not authenticated.");
}

export async function mockRequest<T>(method: Method, path: string, opts: RequestOptions, token: string | null): Promise<T> {
  await wait(120 + Math.random() * 220);
  const q = opts.query ?? {};
  const body = (opts.body ?? {}) as Record<string, unknown>;
  try {
    return clone(route(method, path, q, body, token)) as T;
  } catch (e) {
    if (e instanceof MockHttpError) throw new ApiError(e.status, e.message);
    throw e;
  }
}

function route(method: Method, path: string, q: NonNullable<RequestOptions["query"]>, body: Record<string, unknown>, token: string | null): unknown {
  const m = (re: RegExp) => path.match(re);
  const key = `${method} ${path}`;

  // ---- auth (existing endpoints) ----
  if (key === "POST /auth/login") {
    const email = String(body.email ?? body.username ?? "").toLowerCase();
    const ok = (email === MOCK_ADMIN.email && body.password === MOCK_ADMIN.password) || (email === MOCK_PATIENT.email && body.password === MOCK_PATIENT.password);
    if (!ok) throw new MockHttpError(401, "Invalid email or password.");
    const t: Token = { access_token: email === MOCK_ADMIN.email ? "mock-admin-access" : "mock-patient-access", refresh_token: email === MOCK_ADMIN.email ? "mock-admin-refresh" : "mock-patient-refresh", token_type: "bearer", expires_in: 1800 };
    return t;
  }
  if (key === "POST /auth/refresh") {
    if (body.refresh_token === "mock-admin-refresh") return { access_token: "mock-admin-access", refresh_token: "mock-admin-refresh", token_type: "bearer", expires_in: 1800 } satisfies Token;
    throw new MockHttpError(401, "Invalid refresh token.");
  }
  if (key === "GET /auth/me") {
    if (!token) throw new MockHttpError(401, "Not authenticated.");
    const admin = token === "mock-admin-access";
    return {
      id: admin ? MOCK_ADMIN.id : MOCK_PATIENT.id, email: admin ? MOCK_ADMIN.email : MOCK_PATIENT.email, full_name: admin ? "Admin Reviewer" : "Patient User",
      is_active: true, is_verified: true, is_admin: admin, role: admin ? "admin" : "patient", created_at: new Date().toISOString(), updated_at: new Date().toISOString(),
    } satisfies AdminUser;
  }

  // ---- everything below needs an admin token ----
  if (path.startsWith("/admin/") || path.startsWith("/nlp/") || path.startsWith("/llm/")) requireAdminToken(token);

  // Module 1
  if (key === "GET /admin/overview") {
    const o: OverviewMetrics = {
      api_status: "healthy", db_status: "healthy", redis_status: "degraded", celery_workers: null,
      active_sessions: 3, stuck_sessions: state.stuck.length, flagged_sessions: D.flagged.length, llm_error_rate: 0.022, llm_fallback_rate: 0.031,
      agent_summary: [
        { agent: "symptom", runs: 412, avg_confidence: 74, failures: 3 }, { agent: "medical_history", runs: 409, avg_confidence: 68, failures: 2 },
        { agent: "laboratory", runs: 405, avg_confidence: 71, failures: 5 }, { agent: "risk_prediction", runs: 400, avg_confidence: 63, failures: 4 },
        { agent: "consensus", runs: 398, avg_confidence: 58, failures: 1 },
      ],
      request_series: D.sparkline, recent_audit: D.auditLogs.slice(0, 5), app_version: "0.1.0", environment: "development",
    };
    return o;
  }
  // Module 2
  if (key === "GET /admin/health/db") {
    const h: DbHealth = {
      connected: true, alembic_head: "007_add_patient_habit_fields", expected_head: "007_add_patient_habit_fields", is_at_head: true, stuck_session_count: state.stuck.length,
      orphan_records_summary: [{ table: "agent_outputs", orphans: 0 }, { table: "risk_results", orphans: 0 }, { table: "debate_events", orphans: 1 }], stale_graph_count: state.staleGraphs,
    };
    return h;
  }
  if (key === "GET /admin/health/cache") return state.cache;
  if (key === "POST /admin/db/integrity-scan") { const id = audit("db.integrity_scan", "database", null, "Read-only integrity scan"); return { audit_id: id, checked_tables: 15, issues_found: 1 }; }
  if (key === "POST /admin/db/repair-sessions") {
    const ids = [...state.stuck]; const dry = body.dry_run === true;
    const aid = audit("db.repair_sessions", "analysis_session", null, `${dry ? "Dry-run" : "Recovered"} ${ids.length} stuck sessions (timeout ${body.timeout_minutes}m)`);
    if (!dry) state.stuck = [];
    return { recovered_count: dry ? 0 : ids.length, session_ids: ids, audit_id: aid, dry_run: dry } satisfies RepairResult;
  }
  if (key === "POST /admin/db/invalidate-stale-graphs") { const n = state.staleGraphs; state.staleGraphs = 0; return { audit_id: audit("graph.invalidate_stale", "analysis_session", null, `Invalidated ${n} stale reasoning graphs`), invalidated: n }; }
  if (key === "POST /admin/cache/flush") {
    const prefix = typeof body.prefix === "string" && body.prefix ? body.prefix : undefined;
    const flushed = prefix ? Math.floor(state.cache.key_count / 5) : state.cache.key_count;
    state.cache.key_count -= flushed;
    return { flushed, backend: state.cache.backend, audit_id: audit("cache.flush", "cache", prefix ?? "*", `Flushed ${flushed} keys`) } satisfies FlushResult;
  }

  // Module 3
  if (key === "GET /admin/users") {
    const term = String(q.q ?? "").toLowerCase();
    const rows = D.users.filter((u) => (!term || u.id.includes(term) || u.contact_masked.includes(term)) && (bool(q.is_active) === undefined || u.is_active === bool(q.is_active)) && (bool(q.is_verified) === undefined || u.is_verified === bool(q.is_verified)));
    return paginate(rows, q);
  }
  let mm = m(/^\/admin\/users\/([^/]+)$/);
  if (mm && method === "PATCH") {
    const u = D.users.find((x) => x.id === mm![1]); if (!u) throw new MockHttpError(404, "User not found.");
    if (typeof body.is_active === "boolean") u.is_active = body.is_active;
    if (typeof body.is_verified === "boolean") u.is_verified = body.is_verified;
    u.updated_at = new Date().toISOString();
    audit("user.update", "user", u.id, `is_active=${u.is_active}, is_verified=${u.is_verified}`);
    return u;
  }

  // Module 4
  if (key === "GET /admin/doctors") {
    const term = String(q.q ?? "").toLowerCase();
    const rows = D.doctors.filter((d) => (!term || d.name.toLowerCase().includes(term) || d.hospital_clinic.toLowerCase().includes(term)) && (bool(q.is_verified) === undefined || d.is_verified === bool(q.is_verified)) && (bool(q.is_synthetic) === undefined || d.is_synthetic === bool(q.is_synthetic)) && (!q.specialty || d.specialty === q.specialty) && (!q.city || d.city === q.city));
    return paginate(rows, q);
  }
  if (key === "DELETE /admin/doctors/synthetic") {
    const n = D.doctors.filter((d) => d.is_synthetic).length;
    for (let i = D.doctors.length - 1; i >= 0; i--) if (D.doctors[i].is_synthetic) D.doctors.splice(i, 1);
    return { purged: n, audit_id: audit("doctor.purge_synthetic", "doctor", null, `Purged ${n} synthetic records; reason: ${String(body.reason ?? "n/a")}`) };
  }
  if (key === "POST /admin/doctors/import") {
    const rows = (body.rows as Partial<Doctor>[]) ?? []; const errors: DoctorImportResult["errors"] = []; let imported = 0;
    rows.forEach((r, i) => {
      if (!r.name || !r.specialty) { errors.push({ row: i + 1, message: "name and specialty are required" }); return; }
      D.doctors.unshift({ id: D.newId(), name: r.name, specialty: r.specialty, sub_specialty: r.sub_specialty ?? null, hospital_clinic: r.hospital_clinic ?? "—", city: r.city ?? "—", area: r.area ?? "—", latitude: r.latitude ?? null, longitude: r.longitude ?? null, rating: r.rating ?? 0, rating_count: 0, is_available: true, is_verified: false, is_synthetic: false, is_active: true, record_source: r.record_source ?? "admin_import", last_verified_at: null });
      imported++;
    });
    return { imported, rejected: errors.length, errors, audit_id: audit("doctor.import", "doctor", null, `Imported ${imported}, rejected ${errors.length}`) } satisfies DoctorImportResult;
  }
  mm = m(/^\/admin\/doctors\/([^/]+)\/verify$/);
  if (mm && method === "PATCH") {
    const d = D.doctors.find((x) => x.id === mm![1]); if (!d) throw new MockHttpError(404, "Doctor not found.");
    if (body.is_verified === true && d.is_synthetic) throw new MockHttpError(422, "Synthetic development records cannot be verified.");
    if (typeof body.is_verified === "boolean") { d.is_verified = body.is_verified; d.last_verified_at = body.is_verified ? new Date().toISOString() : null; }
    if (typeof body.is_active === "boolean") d.is_active = body.is_active;
    audit("doctor.verify", "doctor", d.id, `is_verified=${d.is_verified}, is_active=${d.is_active}`);
    return d;
  }
  mm = m(/^\/admin\/doctors\/([^/]+)$/);
  if (mm && method === "PATCH") {
    const d = D.doctors.find((x) => x.id === mm![1]); if (!d) throw new MockHttpError(404, "Doctor not found.");
    Object.assign(d, body); audit("doctor.edit", "doctor", d.id, `Edited fields: ${Object.keys(body).join(", ")}`);
    return d;
  }

  // Module 5
  if (key === "GET /admin/sessions/flagged") {
    const f = String(q.flag ?? ""); return paginate(D.flagged.filter((s) => !f || s.flags.includes(f as never)), q);
  }
  mm = m(/^\/admin\/sessions\/([^/]+)\/audit$/);
  if (mm) { const s = D.flagged.find((x) => x.session_id === mm![1]); if (!s) throw new MockHttpError(404, "Session not found."); return D.auditFor(s); }

  // Module 6
  if (key === "GET /admin/trajectory/calibration") return D.trajectory;
  if (key === "GET /admin/counterfactuals/summary") return { counterfactuals: D.counterfactuals, unsupported_intervention_counts: D.unsupportedCounts };

  // Module 7
  if (key === "GET /admin/ml/models") return D.models;
  if (key === "GET /admin/ml/feedback") return D.feedback;
  if (key === "POST /admin/ml/retrain") throw new MockHttpError(501, "Retraining requires backend extension and authorization (not implemented).");
  if (key === "GET /nlp/ontology") return D.ontology;
  if (key === "GET /nlp/unmapped-phrases") return { total_unmapped: D.unmapped.length, unmapped_phrases: D.unmapped };
  if (key === "POST /nlp/expand-ontology") {
    const phrase = String(body.phrase); D.ontology.dynamic_synonyms[phrase] = String(body.canonical_symptom); D.ontology.total_dynamic_synonyms++;
    const i = D.unmapped.findIndex((u) => u.phrase === phrase); if (i >= 0) D.unmapped.splice(i, 1);
    audit("ontology.approve", "ontology", phrase, `Mapped to ${String(body.canonical_symptom)}`);
    return { status: "ok", phrase, canonical_symptom: body.canonical_symptom };
  }
  if (key === "POST /admin/nlp/reject-phrase") {
    const i = D.unmapped.findIndex((u) => u.phrase === body.phrase); if (i >= 0) D.unmapped.splice(i, 1);
    audit("ontology.reject", "ontology", String(body.phrase), "Rejected mapping"); return { status: "ok" };
  }

  // Module 8
  if (key === "GET /admin/telemetry/llm") return D.telemetry;
  if (key === "GET /admin/audit-logs") {
    const term = String(q.q ?? "").toLowerCase();
    const rows = D.auditLogs.filter((l) => (!term || `${l.action} ${l.detail} ${l.target_id}`.toLowerCase().includes(term)) && (!q.outcome || l.outcome === q.outcome) && (!q.action || l.action.startsWith(String(q.action))));
    return paginate(rows, q);
  }

  // Module 9
  if (key === "GET /admin/workers") return D.parallel;

  throw new MockHttpError(404, `Mock route not found: ${key}`);
}
