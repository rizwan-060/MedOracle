# Reasoning & Debate

- **Branch:** `frontend/reasoning-debate`
- **Screen:** `/reasoning-debate`, linked from the Profile tools menu.
- **Endpoints:** `GET /analysis/history`; `GET /analysis/{session_id}/reasoning-graph`; `POST /analysis/explainability/export`; `GET /consensus/{analysis_id}/result`; `GET /consensus/{analysis_id}/transcript`; `GET /consensus/sessions/{session_id}/stream`.
- **Implemented:** Select an existing analysis, view its graph and contradiction/transcript data, connect/reconnect to debate SSE, and generate/copy a sanitized graph export. Signed-out and empty-history states are supported; closing the screen cancels its stream.
- **Files changed outside this module:** `lib/core/routing/app_router.dart`; `lib/features/patient_profile/screens/patient_profile_screen.dart` (temporarily hides links for modules not yet built).
- **Automated tests:** `test/features/reasoning_debate/reasoning_debate_test.dart` (mock HTTP); scoped analysis passed.
- **Manual testing:** Not performed.
- **Real backend testing:** Not performed.
- **Known issues:** Flutter doctor reports missing Android command-line tools/licenses; Chrome and Windows tooling are available.
