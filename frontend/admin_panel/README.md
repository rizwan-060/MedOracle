# MedOracle Admin Panel

Web-only administrative, clinical-governance and workload-monitoring console for MedOracle.
Built from `ADMIN_PANEL_FRONTEND_SPEC.md` (React + Vite + TypeScript). It is **isolated** from the Flutter app in `frontend/`:
it has its own `package.json`, build and deployment artifact, and imports nothing from the Flutter project.

> The backend `/api/v1/admin/*` endpoints described in the spec do **not exist yet**. Until they do, run the panel in
> **mock mode** (`VITE_USE_MOCKS=true`). All backend work required is listed in [`docs/backend-requirements/README.md`](docs/backend-requirements/README.md).

## Quick start

```bash
cd frontend/admin_panel
cp .env.example .env          # Windows: copy .env.example .env
npm install
npm run dev                   # http://localhost:5174
```

Mock-mode logins (only when `VITE_USE_MOCKS=true`):

| Account | Password | Result |
|---|---|---|
| `admin@medoracle.local` | `admin123` | Admin – full console |
| `patient@example.com` | `patient123` | Signs in, then **403 Permission Denied** (non-admin) |

| Script | Purpose |
|---|---|
| `npm run dev` | Dev server with HMR (port 5174) |
| `npm run build` | Type-check + production bundle in `dist/` |
| `npm run typecheck` | TypeScript only |
| `npm test` | Vitest smoke tests (schemas, auth, modules 1/3/4/5) against the mock API |

## Environment variables

| Variable | Default | Meaning |
|---|---|---|
| `VITE_API_BASE_URL` | `http://localhost:8000` | FastAPI origin (no trailing slash). Empty = same-origin `/api` (use with `VITE_DEV_PROXY_TARGET`). |
| `VITE_USE_MOCKS` | `true` in `.env.example` | `true` = in-memory mock admin API. **Must be `false` in staging/production.** |
| `VITE_TOKEN_PERSISTENCE` | `memory` | `memory` (safest; re-login on reload) or `session` (survives tab refresh). Tokens are **never** put in `localStorage` or URLs. |
| `VITE_APP_ENV` | `development` | Label for the environment pill. |

## Folder hierarchy

```text
frontend/admin_panel/
├── index.html · package.json · tsconfig.json · vite.config.ts · tailwind.config.ts · postcss.config.js
├── docs/backend-requirements/README.md   # API contract + backend changes needed
└── src/
    ├── app/
    │   ├── App.tsx · routes.tsx · ThemeProvider.tsx · RequireAdminAuth.tsx · session.ts
    │   └── layouts/AdminShell.tsx         # sidebar, top bar, status dots, disclaimer footer
    ├── components/
    │   ├── ui/                            # shadcn-style primitives (button, card, dialog, sheet, tabs, table …)
    │   └── shared/                        # DataTable, ConfirmDialog, InspectorSheet, FlowGraph (React Flow), KpiCard, states…
    ├── features/                          # one folder per module
    │   ├── auth/ (login) · overview/ (M1) · system-health/ (M2) · users/ (M3) · doctors/ (M4)
    │   ├── clinical-audit/ (M5) · forecasting/ (M6) · ml-ontology/ (M7) · telemetry/ (M8) · parallel-monitoring/ (M9)
    ├── lib/                               # apiClient, authStore, api (endpoints), schemas (Zod), format, hooks, mock/
    └── types/                             # DTOs aligned with backend Pydantic schemas
```

## Modules, routes and backend readiness

| # | Module | Route | Backend classification |
|---|---|---|---|
| – | Admin login | `/login` | Existing (`/auth/login`, `/auth/me`) + **extension** (`is_admin`) |
| 1 | Operations Overview | `/` | Extension + future (Celery) |
| 2 | System & DB Health | `/system/health` | Extension |
| 9 | Parallel & Distributed Monitoring | `/system/parallel` | Extension + future (Step 15.2 Celery, optional mpi4py) |
| 3 | Users | `/users` | Extension |
| 4 | Doctor Directory (+ batch import, purge synthetic) | `/doctors` | Existing tables + extension |
| 5 | Debate, Consensus & Safety Audit (+ React Flow reasoning graph) | `/clinical/audit` | Existing models + extension |
| 6 | Trajectory & Counterfactual Oversight (read-only) | `/clinical/forecasting` | Extension |
| 7 | ML Registry & NLP Ontology | `/ml` | Existing `/nlp/*` + extension |
| 8 | LLM Telemetry & Audit Logs | `/telemetry` | Existing `/llm/status` + extension |

Modules show a distinct **“backend endpoint not available yet”** panel if a real call returns 404/405/501, so the console degrades gracefully.

## How the spec is implemented

- **Auth & guards:** `/login` → `POST /auth/login` → `GET /auth/me` → admin check; protected routes via `RequireAdminAuth`; in-memory tokens; single-flight silent refresh on `401`; `403` renders *Permission denied*. Frontend guards are UX only – the backend must enforce `require_admin`.
- **Destructive actions** (session recovery, cache flush, user deactivation, synthetic purge, retrain) use `ConfirmDialog`: consequence text, optional audit reason (Zod-validated), toast feedback; the backend writes the immutable audit entry.
- **States everywhere:** skeleton loading, empty (with reset-filters), recoverable error (HTTP code + Retry), 401/403, and *degraded infrastructure* banners (Redis in-memory fallback, Celery offline, mpi4py unconfigured).
- **Privacy:** clinical views show only pseudonymous `patient_ref`; no identity-reveal control; users table shows masked contact; exports exclude PII; clinical outputs are read-only; persistent research-prototype footer; counterfactuals carry *heuristic · non-validated* badges.
- **Parallel monitoring:** LangGraph (existing) vs Celery (planned, Step 15.2) vs mpi4py (future) are separately badged. Worker/rank views can be previewed with the **Illustrative sample** switch, always labelled *SAMPLE – not live*. The panel observes only; it never controls processes.
- **UI:** light/dark themes (CSS variables + Tailwind `dark:`), desktop-first (≥1024 px), collapsible sidebar, slide-over inspector drawers that preserve table filters.

## Decisions to confirm (spec §22)

1. **mpi4py scope** – shown strictly as *Future integration*; nothing in the panel depends on it.
2. **Token persistence** – default `memory`; switch with `VITE_TOKEN_PERSISTENCE=session` if you prefer tab-refresh convenience.
3. **Retraining / model switching** – the UI can *request* retraining (gated, audited) but never switches models directly; keep CLI-only if not approved.
4. **Deployment origin** – dev origin is `http://localhost:5174`; add the real origin to backend CORS/CSP before staging.

## Not included on purpose

Appointment booking, push notifications, Super-Admin/role-promotion UI, patient identity reveal, raw SQL console, silent edits to clinical outputs, browser control of MPI processes.
