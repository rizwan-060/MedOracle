# Backend requirements for the Admin Panel

The panel is complete on the frontend but the admin API does not exist yet (`backend/app/api/v1/` has no `admin.py`; `User` has no
`is_admin`/`role`; no `admin_audit_logs` table). Classification follows the spec: **A** existing · **B** needs backend extension ·
**C** future infrastructure · **D** needs supervisor approval. Payload shapes below are exactly what `src/types/index.ts` and `src/lib/api.ts` expect.

## 1. Authorization (blocks every module)

1. Add `is_admin: bool = False` (or `role`) to `users`; new Alembic revision after `007_add_patient_habit_fields`.
2. Expose it in `UserResponse` so `GET /auth/me` returns `is_admin` (the panel treats missing/false as **403 Permission denied**).
3. Add a `require_admin` dependency in `security.py`; attach it to **every** `/api/v1/admin/*` route (frontend guards are UX only).
4. Admin role assignment only through a backend CLI / seed script – no endpoint (spec §10 Module 3).
5. Login for deactivated accounts already returns `403`; keep that.

## 2. Immutable audit log

Table `admin_audit_logs`: `id`, `created_at`, `admin_id` (exposed to UI as opaque `admin_ref`), `action` (e.g. `doctor.verify`, `cache.flush`, `user.update`),
`target_type`, `target_id`, `outcome` (`success|failure`), `detail`. Insert-only (no update/delete route; optionally a DB trigger).
Every mutating admin endpoint writes one row and returns its `audit_id`.

## 3. Endpoints

All paths relative to `/api/v1`. List endpoints return `{ "items": [...], "total": n, "limit": n, "offset": n }`.

| Module | Endpoint | Class | Notes |
|---|---|---|---|
| Auth | `POST /auth/login`, `POST /auth/refresh`, `GET /auth/me` | A (+B field) | Exists. Panel sends `{email, username, password}`. |
| 1 | `GET /admin/overview` | B/C | `api_status, db_status, redis_status, celery_workers (null if not deployed), active_sessions, stuck_sessions, flagged_sessions, llm_error_rate, llm_fallback_rate, agent_summary[], request_series[], recent_audit[], app_version, environment` |
| 2 | `GET /admin/health/db` | B | `connected, alembic_head, expected_head, is_at_head, stuck_session_count, orphan_records_summary[], stale_graph_count` |
| 2 | `GET /admin/health/cache` *(added)* | B | `backend ("redis"\|"in_memory"), healthy, hits, misses, key_count, prefixes[]` from `CacheManager` / `RedisSessionAndDebateStore.health_check()` |
| 2 | `POST /admin/db/integrity-scan` *(added)* | B | Read-only. → `{audit_id, checked_tables, issues_found}` |
| 2 | `POST /admin/db/repair-sessions` | B | `{timeout_minutes, dry_run}` → `{recovered_count, session_ids, audit_id, dry_run}`. Marks `running` sessions older than the timeout as `failed`. |
| 2 | `POST /admin/db/invalidate-stale-graphs` *(added)* | B | Clears `reasoning_graph*` where `reasoning_graph_source_hash` is stale → `{audit_id, invalidated}` |
| 2 | `POST /admin/cache/flush` | B | `{prefix?}` → `{flushed, backend, audit_id}` |
| 3 | `GET /admin/users` | B | Query `q, is_active, is_verified, limit, offset`. Row: `id, contact_masked, is_active, is_verified, created_at, updated_at, assessment_count`. **Never return name/raw email.** |
| 3 | `PATCH /admin/users/{id}` | B | `{is_active?, is_verified?}` → updated row + audit |
| 4 | `GET /admin/doctors` | A/B | Query `q, is_verified, is_synthetic, specialty, city, limit, offset`. Row = `Doctor` model fields. |
| 4 | `PATCH /admin/doctors/{id}` *(added)* | B | Edit permitted directory fields only (`name, specialty, sub_specialty, hospital_clinic, city, area, latitude, longitude, is_available`) |
| 4 | `PATCH /admin/doctors/{id}/verify` | B | `{is_verified, is_active?}`. Reject `is_verified=true` when `is_synthetic=true` (422); set `last_verified_at`. |
| 4 | `DELETE /admin/doctors/synthetic` | B | Body `{reason}` → `{purged, audit_id}` (only `is_synthetic=true`) |
| 4 | `POST /admin/doctors/import` | B | `{rows:[...]}` → `{imported, rejected, errors:[{row,message}], audit_id}`. Re-validate server-side (DB check constraints on lat/long/rating); imported rows are unverified, non-synthetic. |
| 5 | `GET /admin/sessions/flagged` | A/B | Query `flag, limit, offset`. Row: `session_id, patient_ref, status, urgency_level, consensus_score, epistemic_doubt_score, debate_rounds_count, has_minority_dissent, flags[], created_at`. Flags: `minority_dissent, unresolved_divergence, high_epistemic_doubt, safety_override`. |
| 5 | `GET /admin/sessions/{id}/audit` | A/B | `agent_outputs[], debate_events[], reasoning_graph (ReasoningGraphSchema), consensus_verdict, patient_ref`. Existing `/analysis/{id}/reasoning-graph` and `/consensus/{id}/transcript` are user-scoped, so cross-patient admin versions are required. |
| 6 | `GET /admin/trajectory/calibration` | B | `{calibration[], drift[], forecasts[]}` (30/180/365-day horizons) |
| 6 | `GET /admin/counterfactuals/summary` | B | `{counterfactuals[], unsupported_intervention_counts[]}`; every scenario `is_clinically_validated=false` |
| 7 | `GET /admin/ml/models` | B | `trained_models` incl. `metrics`, `is_active` |
| 7 | `GET /admin/ml/feedback` *(added)* | B | `diagnostic_feedbacks` queue |
| 7 | `POST /admin/ml/retrain` | B/D | `{target}` → `{audit_id}`; gated, authorized, async |
| 7 | `GET /nlp/ontology`, `GET /nlp/unmapped-phrases`, `POST /nlp/expand-ontology` | A | Exist, but currently protected by `get_current_user`; admin-only guard recommended. |
| 7 | `POST /admin/nlp/reject-phrase` *(added)* | B | `{phrase}` |
| 8 | `GET /llm/status` | A | Exists (`configured_default, cache_backend, cache_enabled, providers`). |
| 8 | `GET /admin/telemetry/llm` | B | `providers[] (latency p50/p95/p99, tokens), latency_series[], fallback_events[], rate_limit_events, configured_default, cache_backend` – needs an LLM request telemetry store |
| 8 | `GET /admin/audit-logs` | B | Query `q, outcome, action (prefix), limit, offset` |
| 9 | `GET /admin/workers` | B/C/D | `{celery_configured, mpi_configured, workers[], tasks[], edges[], throughput_series[], langgraph_branches[]}`. Celery inspection needs Step 15.2; any mpi4py adapter needs supervisor approval. |

## 4. Privacy rules the backend must enforce

- `patient_ref` = truncated HMAC of `user_id` with a server secret (stable, non-reversible). Clinical/debate/forecast responses must never include names, emails or contact data.
- Admin user listings return masked contact metadata only.
- Clinical outputs (agent findings, verdicts, safety warnings, forecasts) are read-only for admins – no mutation endpoints.
- Audit-log and telemetry exports must exclude patient PII.

## 5. Platform settings

- Add the admin origin (dev: `http://localhost:5174`) to the backend CORS allowlist (`cors_origins`); strict allowlist and CSP in production.
- Keep `VITE_USE_MOCKS=false` outside local development.
- The Alembic head is currently `007_add_patient_habit_fields` (chain: 006 → `007_sync_schema_models` → `007_add_patient_habit_fields`); the db-health endpoint should read the head from the Alembic script directory instead of hard-coding it.
