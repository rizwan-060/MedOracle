import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { QueryClientProvider } from "@tanstack/react-query";
import { MemoryRouter, Route, Routes } from "react-router-dom";
import { Toaster } from "sonner";
import { queryClient } from "@/lib/hooks";
import { authStore } from "@/lib/authStore";
import { signIn } from "@/app/session";
import { ApiError } from "@/lib/apiError";
import { doctorImportRowSchema, loginSchema, repairSchema } from "@/lib/schemas";
import { ThemeProvider } from "@/app/ThemeProvider";
import { RequireAdminAuth } from "@/app/RequireAdminAuth";
import { AdminShell } from "@/app/layouts/AdminShell";
import { LoginPage } from "@/features/auth/LoginPage";
import OverviewPage from "@/features/overview/OverviewPage";
import SystemHealthPage from "@/features/system-health/SystemHealthPage";
import UsersPage from "@/features/users/UsersPage";
import DoctorsPage from "@/features/doctors/DoctorsPage";
import { DoctorImportDialog } from "@/features/doctors/DoctorImportDialog";
import ClinicalAuditPage from "@/features/clinical-audit/ClinicalAuditPage";
import ForecastingPage from "@/features/forecasting/ForecastingPage";
import MlOntologyPage from "@/features/ml-ontology/MlOntologyPage";
import TelemetryPage from "@/features/telemetry/TelemetryPage";
import ParallelMonitoringPage from "@/features/parallel-monitoring/ParallelMonitoringPage";

// ---------- Test fixtures (pure unit-test stubs; never bundled into app code) ----------
const NOW = "2026-12-20T12:00:00Z";
const ADMIN_USER = {
  id: "adm_test_01",
  email: "reviewer@example.test",
  full_name: "Test Reviewer",
  is_active: true,
  is_verified: true,
  is_admin: true,
  role: "admin",
  created_at: NOW,
  updated_at: NOW,
};
const NON_ADMIN_USER = { ...ADMIN_USER, id: "usr_test_02", email: "user@example.test", is_admin: false, role: "patient" };
const TEST_TOKEN = { access_token: "test-access-token", refresh_token: "test-refresh-token", token_type: "bearer", expires_in: 1800 };

const OVERVIEW_DATA = {
  api_status: "healthy",
  db_status: "healthy",
  redis_status: "degraded",
  celery_workers: null,
  active_sessions: 4,
  stuck_sessions: 1,
  flagged_sessions: 2,
  llm_error_rate: 0.01,
  llm_fallback_rate: 0.02,
  agent_summary: [],
  request_series: [{ t: "10:00", requests: 12, errors: 0 }],
  recent_audit: [{ id: "aud_1", created_at: NOW, admin_ref: "adm_1", action: "cache.flush", target_type: "cache", target_id: null, outcome: "success", detail: "Cleared prefix" }],
  app_version: "0.1.0",
  environment: "development",
};

const DB_HEALTH = {
  connected: true,
  alembic_head: "007_add_patient_habit_fields",
  expected_head: "007_add_patient_habit_fields",
  is_at_head: true,
  stuck_session_count: 2,
  orphan_records_summary: [{ table: "agent_outputs", orphans: 0 }],
  stale_graph_count: 3,
};

const CACHE_HEALTH = {
  backend: "in_memory",
  healthy: true,
  hits: 100,
  misses: 20,
  key_count: 42,
  prefixes: ["analysis:", "ontology:"],
};

const USERS_PAGE_DATA = {
  items: [
    { id: "usr_aaaaaaaaaaaaa", contact_masked: "u***@example.test", is_active: true, is_verified: true, created_at: NOW, updated_at: NOW, assessment_count: 3 },
    { id: "usr_bbbbbbbbbbbbb", contact_masked: "d***@example.test", is_active: false, is_verified: false, created_at: NOW, updated_at: NOW, assessment_count: 0 },
  ],
  total: 2,
  limit: 10,
  offset: 0,
};

const DOCTORS_PAGE_DATA = {
  items: [
    {
      id: "doc_1", name: "Dr. Synthetic", specialty: "Cardiology", sub_specialty: null,
      hospital_clinic: "Demo Clinic", city: "Lahore", area: "DHA", latitude: 31.5, longitude: 74.3,
      rating: 4.5, rating_count: 10, is_available: true, is_verified: false, is_synthetic: true,
      is_active: true, record_source: "seed_synthetic", last_verified_at: null,
    },
  ],
  total: 1,
  limit: 10,
  offset: 0,
};

const FLAGGED_DATA = {
  items: [
    {
      session_id: "sess_1", patient_ref: "pt_1a2b3c4d", status: "completed", urgency_level: "high",
      consensus_score: 0.62, epistemic_doubt_score: 0.74, debate_rounds_count: 2, has_minority_dissent: true,
      flags: ["minority_dissent"], created_at: NOW,
    },
  ],
  total: 1,
  limit: 10,
  offset: 0,
};

const SESSION_AUDIT_EMPTY = {
  session_id: "sess_1",
  patient_ref: "pt_1a2b3c4d",
  agent_outputs: [],
  debate_events: [],
  reasoning_graph: null,
  consensus_verdict: null,
};

const TRAJECTORY_DATA = {
  calibration: [
    { horizon_days: 30, predicted_mean: 0.1, observed_rate: 0.12, n: 10 },
    { horizon_days: 30, predicted_mean: 0.3, observed_rate: 0.28, n: 12 },
    { horizon_days: 30, predicted_mean: 0.5, observed_rate: 0.49, n: 8 },
    { horizon_days: 30, predicted_mean: 0.7, observed_rate: 0.66, n: 6 },
  ],
  drift: [
    { month: "2026-03", horizon_days: 30, brier: 0.14 },
    { month: "2026-01", horizon_days: 30, brier: 0.19 },
    { month: "2026-02", horizon_days: 30, brier: 0.16 },
  ],
  forecasts: [
    {
      id: "fc_1", patient_ref: "pt_1a2b3c4d", disease_domain: "cardiovascular", overall_direction: "stable",
      current_risk_percent: 18, epistemic_doubt_score: 0.22, model_version: "v1.0",
      horizons: [{ horizon_days: 30, risk_percent: 19, lower: 15, upper: 24 }],
      has_observation: true, created_at: NOW,
    },
  ],
};

const COUNTERFACTUALS_DATA = { counterfactuals: [], unsupported_intervention_counts: [] };

const ML_MODELS = [
  {
    id: "mdl_1", name: "heart_rf", version: "v1.2", target_disease: "heart_disease", algorithm: "RandomForest",
    dataset_source: "synthetic_eval", metrics: { auroc: 0.88 }, is_active: true, created_at: NOW,
  },
];

const ML_FEEDBACK = [
  { id: "fb_1", target: "heart_disease", label: "positive", status: "pending", created_at: NOW },
];

const ONTOLOGY = {
  total_canonical_symptoms: 2,
  canonical_symptoms: ["chest_pain", "dyspnea"],
  total_synonyms: 6,
  total_dynamic_synonyms: 0,
  dynamic_synonyms: {},
};

const UNMAPPED = {
  total_unmapped: 1,
  unmapped_phrases: [
    {
      phrase: "tight chest", occurrence_count: 4, first_seen: NOW, last_seen: NOW,
      suggested_matches: [{ canonical_symptom: "chest_pain", similarity_score: 0.91, reference_phrase: "chest tightness" }],
    },
  ],
};

const LLM_TELEMETRY = {
  providers: [{ provider: "ollama", model: "llama3", requests: 25, errors: 1, p50_ms: 420, p95_ms: 910, p99_ms: 1200, tokens_in: 1200, tokens_out: 600 }],
  latency_series: [{ t: "10:00", p50: 420, p95: 910 }],
  fallback_events: [],
  rate_limit_events: 0,
  configured_default: "ollama",
  cache_backend: "in_memory",
};

const WORKERS_DATA = {
  celery_configured: false,
  mpi_configured: false,
  workers: [],
  tasks: [],
  edges: [],
  jobs: [],
  throughput_series: [{ t: "10:00", parallel_ms: 420, sequential_ms: 950, throughput: 2.3 }],
  langgraph_branches: [{ name: "SymptomAgent", duration_ms: 210 }],
};

// ---------- Fetch stub helper ----------
type RouteHandler = (url: URL, init?: RequestInit) => Response | Promise<Response>;
function jsonRes(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

let customHandlers: Record<string, RouteHandler> = {};

function installFetchStub() {
  vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
    const raw = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
    const url = new URL(raw);
    const method = (init?.method ?? "GET").toUpperCase();
    const key = `${method} ${url.pathname}`;
    if (customHandlers[key]) return customHandlers[key](url, init);
    if (customHandlers[url.pathname]) return customHandlers[url.pathname](url, init);

    if (key === "POST /api/v1/auth/login") {
      const body = init?.body ? JSON.parse(String(init.body)) : {};
      if (body.password === "valid-pass") return jsonRes(TEST_TOKEN);
      return jsonRes({ detail: "Invalid credentials" }, 401);
    }
    if (key === "POST /api/v1/auth/refresh") return jsonRes(TEST_TOKEN);
    if (key === "GET /api/v1/auth/me") return jsonRes(ADMIN_USER);
    if (key === "GET /api/v1/admin/overview") return jsonRes(OVERVIEW_DATA);
    if (key === "GET /api/v1/admin/health/db") return jsonRes(DB_HEALTH);
    if (key === "GET /api/v1/admin/health/cache") return jsonRes(CACHE_HEALTH);
    if (key === "POST /api/v1/admin/db/repair-sessions") {
      const b = JSON.parse(String(init?.body ?? "{}"));
      if (!b.dry_run && b.timeout_minutes === 10080 && b.invalidate_stale_hashes) {
        return jsonRes({ audit_log_id: "aud_graph_5678", dry_run: false, repaired_count: 0, repaired_session_ids: [], stale_hashes_invalidated: 3 });
      }
      return jsonRes({ audit_id: "aud_repair_1234", dry_run: !!b.dry_run, recovered_count: 2, session_ids: ["s1", "s2"], stale_hashes_invalidated: 0 });
    }
    if (key === "POST /api/v1/admin/cache/flush") return jsonRes({ audit_id: "aud_flush_9012", flushed: 42, backend: "in_memory" });
    if (key === "GET /api/v1/admin/users") {
      const active = url.searchParams.get("is_active");
      const items = active ? USERS_PAGE_DATA.items.filter((u) => String(u.is_active) === active) : USERS_PAGE_DATA.items;
      return jsonRes({ items, total: items.length, limit: 10, offset: 0 });
    }
    if (key.startsWith("PATCH /api/v1/admin/users/")) return jsonRes({ ...USERS_PAGE_DATA.items[0], is_active: false });
    if (key === "GET /api/v1/admin/doctors") return jsonRes(DOCTORS_PAGE_DATA);
    if (key === "GET /api/v1/admin/sessions/flagged") return jsonRes(FLAGGED_DATA);
    if (key === "GET /api/v1/admin/sessions/sess_1/audit") return jsonRes(SESSION_AUDIT_EMPTY);
    if (key === "GET /api/v1/admin/trajectory/calibration") return jsonRes(TRAJECTORY_DATA);
    if (key === "GET /api/v1/admin/counterfactuals/summary") return jsonRes(COUNTERFACTUALS_DATA);
    if (key === "GET /api/v1/admin/ml/models") return jsonRes(ML_MODELS);
    if (key === "GET /api/v1/admin/ml/feedback") return jsonRes(ML_FEEDBACK);
    if (key === "POST /api/v1/admin/ml/retrain") return jsonRes({ audit_id: "aud_retrain_3344" });
    if (key === "GET /api/v1/nlp/ontology") return jsonRes(ONTOLOGY);
    if (key === "GET /api/v1/nlp/unmapped-phrases") return jsonRes(UNMAPPED);
    if (key === "POST /api/v1/nlp/expand-ontology") return jsonRes({ status: "ok" });
    if (key === "GET /api/v1/admin/telemetry/llm") return jsonRes(LLM_TELEMETRY);
    if (key === "GET /api/v1/admin/audit-logs") return jsonRes({ items: [], total: 0, limit: 10, offset: 0 });
    if (key === "GET /api/v1/admin/workers") return jsonRes(WORKERS_DATA);
    return jsonRes({ detail: `Unhandled stub: ${key}` }, 404);
  });
}

const wrap = (ui: React.ReactElement, initialEntries = ["/"]) =>
  render(
    <ThemeProvider>
      <QueryClientProvider client={queryClient}>
        <MemoryRouter initialEntries={initialEntries}>
          {ui}
          <Toaster />
        </MemoryRouter>
      </QueryClientProvider>
    </ThemeProvider>,
  );

beforeEach(() => {
  customHandlers = {};
  authStore.clear();
  queryClient.clear();
  globalThis.localStorage?.clear();
  installFetchStub();
});

afterEach(() => {
  vi.restoreAllMocks();
});

describe("Zod schemas", () => {
  it("rejects bad login input", () => {
    expect(loginSchema.safeParse({ email: "nope", password: "" }).success).toBe(false);
    expect(loginSchema.safeParse({ email: "a@b.co", password: "x" }).success).toBe(true);
  });
  it("validates doctor import rows against DB constraints", () => {
    const base = { name: "Dr. X", specialty: "Cardiology", hospital_clinic: "City Heart Clinic", city: "Lahore", area: "DHA" };
    expect(doctorImportRowSchema.safeParse(base).success).toBe(true);
    expect(doctorImportRowSchema.safeParse({ ...base, latitude: 120 }).success).toBe(false);
    expect(doctorImportRowSchema.safeParse({ ...base, rating: 9 }).success).toBe(false);
    expect(doctorImportRowSchema.safeParse({ ...base, name: "" }).success).toBe(false);
  });
  it("bounds the stuck-session timeout", () => {
    expect(repairSchema.safeParse({ timeout_minutes: 1, dry_run: true }).success).toBe(false);
    expect(repairSchema.safeParse({ timeout_minutes: 30, dry_run: true }).success).toBe(true);
  });
});

describe("authentication & RequireAdminAuth", () => {
  it("signs in an admin and keeps the token in memory only", async () => {
    const u = await signIn("reviewer@example.test", "valid-pass");
    expect(u.is_admin).toBe(true);
    expect(authStore.get().accessToken).toBe(TEST_TOKEN.access_token);
    expect(JSON.stringify(globalThis.localStorage ?? {})).not.toContain(TEST_TOKEN.access_token);
  });

  it("rejects wrong credentials with 401", async () => {
    await expect(signIn("reviewer@example.test", "wrong-pass")).rejects.toMatchObject({ status: 401 });
  });

  it("denies non-admin accounts with 403 and clears auth state", async () => {
    customHandlers["GET /api/v1/auth/me"] = () => jsonRes(NON_ADMIN_USER);
    await expect(signIn("user@example.test", "valid-pass")).rejects.toBeInstanceOf(ApiError);
    expect(authStore.get().accessToken).toBeNull();
  });

  it("retries /auth/me when clicking Retry after a server failure", async () => {
    let calls = 0;
    customHandlers["GET /api/v1/auth/me"] = () => {
      calls += 1;
      if (calls === 1) return jsonRes({ detail: "Temporary failure" }, 500);
      return jsonRes(ADMIN_USER);
    };
    authStore.set({ accessToken: TEST_TOKEN.access_token, refreshToken: TEST_TOKEN.refresh_token, user: null });

    wrap(
      <Routes>
        <Route element={<RequireAdminAuth />}>
          <Route path="/" element={<div>Protected console</div>} />
        </Route>
        <Route path="/login" element={<div>Login screen</div>} />
      </Routes>,
    );

    const retryBtn = await screen.findByRole("button", { name: /retry/i });
    expect(calls).toBe(1);
    await userEvent.click(retryBtn);
    expect(await screen.findByText("Protected console")).toBeInTheDocument();
    expect(calls).toBe(2);
  });

  it("refreshes token once on 401 before succeeding", async () => {
    let meCalls = 0;
    customHandlers["GET /api/v1/auth/me"] = () => {
      meCalls += 1;
      if (meCalls === 1) return jsonRes({ detail: "Expired token" }, 401);
      return jsonRes(ADMIN_USER);
    };
    authStore.set({ accessToken: "expired-token", refreshToken: TEST_TOKEN.refresh_token, user: null });

    wrap(
      <Routes>
        <Route element={<RequireAdminAuth />}>
          <Route path="/" element={<div>Console after refresh</div>} />
        </Route>
      </Routes>,
    );

    expect(await screen.findByText("Console after refresh")).toBeInTheDocument();
    expect(meCalls).toBe(2);
    expect(authStore.get().accessToken).toBe(TEST_TOKEN.access_token);
  });

  it("LoginPage validates inputs and submits valid credentials", async () => {
    wrap(
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route path="/" element={<div>Signed in home</div>} />
      </Routes>,
      ["/login"],
    );

    await userEvent.click(screen.getByRole("button", { name: /sign in/i }));
    expect(await screen.findByText(/Email is required/i)).toBeInTheDocument();

    await userEvent.type(screen.getByLabelText(/email/i), "reviewer@example.test");
    await userEvent.type(screen.getByLabelText(/password/i), "valid-pass");
    await userEvent.click(screen.getByRole("button", { name: /sign in/i }));
    expect(await screen.findByText("Signed in home")).toBeInTheDocument();
  });
});

describe("admin console modules (fetch stubs)", () => {
  beforeEach(() => {
    authStore.set({ accessToken: TEST_TOKEN.access_token, refreshToken: TEST_TOKEN.refresh_token, user: ADMIN_USER });
  });

  it("AdminShell opens mobile navigation drawer on menu click", async () => {
    wrap(
      <Routes>
        <Route element={<AdminShell />}>
          <Route path="/" element={<div>Overview slot</div>} />
        </Route>
      </Routes>,
    );
    await userEvent.click(screen.getByRole("button", { name: /open navigation menu/i }));
    const drawer = await screen.findByRole("dialog", { name: /medoracle/i });
    expect(within(drawer).getByRole("button", { name: /close navigation menu/i })).toBeInTheDocument();
    await userEvent.click(within(drawer).getByRole("link", { name: /overview/i }));
    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
  });

  it("Module 1 shows KPIs, degraded banners, empty agent state, and View all link", async () => {
    wrap(<OverviewPage />);
    expect(await screen.findByText(/InMemoryCacheBackend/i)).toBeInTheDocument();
    expect(screen.getByText(/Celery workers are offline/i)).toBeInTheDocument();
    expect(screen.getByText(/No agent execution metrics recorded yet/i)).toBeInTheDocument();
    expect(screen.getByRole("link", { name: /view all/i })).toHaveAttribute("href", "/telemetry");
  });

  it("Module 2 displays DB/cache health, runs repair dry-run, invalidates graphs, and enforces flush reason", async () => {
    wrap(<SystemHealthPage />);
    expect(await screen.findByText("007_add_patient_habit_fields")).toBeInTheDocument();
    expect(screen.getByText(/In-memory fallback/i)).toBeInTheDocument();

    await userEvent.click(screen.getByRole("button", { name: /preview recovery/i }));
    const repairDialog = await screen.findByRole("dialog");
    await userEvent.click(within(repairDialog).getByRole("button", { name: /run preview/i }));
    expect(await screen.findByText(/Would recover 2 session\(s\) \(audit aud_repa\)/i)).toBeInTheDocument();

    await userEvent.click(screen.getByRole("button", { name: /invalidate 3 stale graph/i }));
    const graphDialog = await screen.findByRole("dialog");
    await userEvent.click(within(graphDialog).getByRole("button", { name: /^invalidate$/i }));
    expect(await screen.findByText(/Invalidated 3 stale reasoning graph\(s\) \(audit aud_grap\)/i)).toBeInTheDocument();

    await userEvent.click(screen.getByRole("button", { name: /flush all keys/i }));
    const flushDialog = await screen.findByRole("dialog");
    await userEvent.click(within(flushDialog).getByRole("button", { name: /flush cache/i }));
    expect(await within(flushDialog).findByText(/Provide a short reason/i)).toBeInTheDocument();

    await userEvent.type(within(flushDialog).getByLabelText(/reason/i), "Reset stale cache entries");
    await userEvent.click(within(flushDialog).getByRole("button", { name: /flush cache/i }));
    expect(await screen.findByText(/Flushed 42 key\(s\) from in_memory \(audit aud_flus\)/i)).toBeInTheDocument();
  });

  it("Module 3 lists masked users, filters, and invalidates audit logs on deactivate", async () => {
    const invSpy = vi.spyOn(queryClient, "invalidateQueries");
    wrap(<UsersPage />);
    const rows = await screen.findAllByRole("row");
    expect(rows.length).toBeGreaterThan(2);
    expect(screen.queryByText(/@gmail\.com/)).not.toBeInTheDocument();

    await userEvent.click(screen.getByText("u***@example.test"));
    const drawer = await screen.findByRole("dialog");
    await userEvent.click(within(drawer).getByRole("switch", { name: /account active/i }));
    const confirm = await screen.findByRole("dialog", { name: /deactivate account/i });
    await userEvent.click(within(confirm).getByRole("button", { name: /deactivate/i }));
    await waitFor(() => expect(invSpy).toHaveBeenCalledWith({ queryKey: ["audit-logs"] }));
  });

  it("Module 4 flags synthetic records and requires a reason to purge", async () => {
    wrap(<DoctorsPage />);
    expect((await screen.findAllByText("Synthetic")).length).toBeGreaterThan(0);
    await userEvent.click(screen.getByRole("button", { name: /purge synthetic/i }));
    const dialog = await screen.findByRole("dialog");
    await userEvent.click(within(dialog).getByRole("button", { name: /purge synthetic records/i }));
    expect(await within(dialog).findByText(/Provide a short reason/i)).toBeInTheDocument();
  });

  it("DoctorImportDialog reports JSON parse errors cleanly", async () => {
    wrap(<DoctorImportDialog open onOpenChange={() => {}} />);
    const textarea = await screen.findByLabelText(/import data/i);
    await userEvent.type(textarea, "{{invalid json");
    expect(await screen.findByText(/Could not parse input as JSON or CSV/i)).toBeInTheDocument();
  });

  it("Module 5 shows pseudonymous refs and explicit empty agent/debate states", async () => {
    wrap(<ClinicalAuditPage />);
    const refs = await screen.findAllByText(/^pt_[0-9a-f]{8}$/);
    expect(refs.length).toBeGreaterThan(0);
    expect(screen.getByText(/No names, emails or identity-reveal controls/i)).toBeInTheDocument();

    await userEvent.click(refs[0]);
    const drawer = await screen.findByRole("dialog");
    await userEvent.click(within(drawer).getByRole("tab", { name: /agents/i }));
    expect(await within(drawer).findByText(/No agent outputs recorded for this session/i)).toBeInTheDocument();
    await userEvent.click(within(drawer).getByRole("tab", { name: /debate/i }));
    expect(await within(drawer).findByText(/No debate events recorded for this session/i)).toBeInTheDocument();
  });

  it("Module 6 renders heuristic disclaimer, dynamic calibration bins, and empty state", async () => {
    wrap(<ForecastingPage />);
    expect(await screen.findByText(/not clinically validated/i)).toBeInTheDocument();
    expect(screen.getByText(/heuristic · non-validated/i)).toBeInTheDocument();
    await userEvent.click(screen.getByRole("tab", { name: /calibration & drift/i }));
    expect(await screen.findByText(/Predicted vs observed/i)).toBeInTheDocument();

    queryClient.clear();
    customHandlers["GET /api/v1/admin/trajectory/calibration"] = () => jsonRes({ calibration: [], drift: [], forecasts: [] });
    wrap(<ForecastingPage />);
    const tabs = await screen.findAllByRole("tab", { name: /calibration & drift/i });
    await userEvent.click(tabs[tabs.length - 1]);
    expect(await screen.findByText(/No calibration or drift metrics recorded yet/i)).toBeInTheDocument();
  });

  it("Module 7 shows model registry, feedback extension badge, unmapped approval, and retrain audit invalidation", async () => {
    const invSpy = vi.spyOn(queryClient, "invalidateQueries");
    wrap(<MlOntologyPage />);
    expect(await screen.findByText("heart_rf")).toBeInTheDocument();

    await userEvent.click(screen.getByRole("tab", { name: /feedback queue/i }));
    expect(await screen.findByText(/GET \/admin\/ml\/feedback/i)).toBeInTheDocument();

    await userEvent.click(screen.getByRole("tab", { name: /unmapped phrases/i }));
    await userEvent.click(await screen.findByRole("button", { name: /approve/i }));
    expect(await screen.findByText(/Synonym mapping approved/i)).toBeInTheDocument();

    await userEvent.click(screen.getByRole("tab", { name: /models/i }));
    await userEvent.click(await screen.findByRole("button", { name: /retrain/i }));
    const dialog = await screen.findByRole("dialog");
    await userEvent.type(within(dialog).getByLabelText(/reason/i), "Quarterly calibration retrain");
    await userEvent.click(within(dialog).getByRole("button", { name: /request retraining/i }));
    await waitFor(() => expect(invSpy).toHaveBeenCalledWith({ queryKey: ["audit-logs"] }));
  });

  it("Module 8 includes ml.* action filter and guards empty CSV/JSON exports", async () => {
    wrap(<TelemetryPage />);
    expect(await screen.findByText(/Default provider/i)).toBeInTheDocument();
    const actionFilter = screen.getByLabelText("Action filter");
    expect(within(actionFilter).getByRole("option", { name: "ml.*" })).toBeInTheDocument();

    await userEvent.click(screen.getByRole("button", { name: /csv/i }));
    expect(await screen.findByText(/No audit entries match the current filters to export/i)).toBeInTheDocument();
  });

  it("Module 9 renders LangGraph DAG, degraded banners, sample toggle, and per-job inspector", async () => {
    wrap(<ParallelMonitoringPage />);
    expect(await screen.findByText(/LangGraph agent execution DAG/i)).toBeInTheDocument();
    expect(screen.getByText(/Celery is offline \/ not deployed and mpi4py is unconfigured/i)).toBeInTheDocument();

    // Job lookup against unimplemented backend endpoint shows ExtensionNotice
    await userEvent.type(screen.getByLabelText(/job id lookup/i), "job_missing");
    await userEvent.click(screen.getByRole("button", { name: /inspect job/i }));
    const drawer = await screen.findByRole("dialog");
    expect(await within(drawer).findByText(/not implemented on the backend yet/i)).toBeInTheDocument();
    await userEvent.click(within(drawer).getByRole("button", { name: /close drawer/i }));

    // Toggle illustrative sample and inspect sample job
    await userEvent.click(screen.getByRole("switch", { name: /show illustrative sample/i }));
    expect(await screen.findByText(/SAMPLE DATA — not live/i)).toBeInTheDocument();
    await userEvent.click(await screen.findByText("job_sample_02"));
    const sampleDrawer = await screen.findByRole("dialog");
    expect(await within(sampleDrawer).findByText(/Heartbeat timed out on mpi-rank-2/i)).toBeInTheDocument();
  });
});
