# Developer Tools

- **Branch:** `frontend/developer-tools`
- **Screen:** `/developer-tools`, linked from the Profile tools menu only in debug builds.
- **Endpoints:** prediction cardiovascular, diabetes, symptom, and feedback routes; NLP ontology, unmapped phrases, entity extraction, and ontology expansion; LLM status and test; symptom, medical-history, laboratory, risk-prediction, and pipeline agent tests.
- **Implemented:** Debug-only endpoint console with request schema hints, editable JSON bodies, and formatted responses. Requires sign-in for the screen; requires explicit non-empty JSON requests. Feedback submission and ontology expansion require confirmation. NLP extraction also requires confirmation when `record_unmapped` is omitted or true.
- **Safety:** Shows a synthetic-input-only warning and does not include sample patient values in request editors. Backend test routes may still apply defaults to omitted fields; do not enter identifiers or real patient notes.
- **Files changed outside this module:** `lib/core/routing/app_router.dart`; `lib/features/patient_profile/screens/patient_profile_screen.dart`.
- **Automated tests:** `test/features/developer_tools/developer_tools_test.dart` (mock HTTP); scoped analysis passed.
- **Manual testing:** Not performed.
- **Real backend testing:** Not performed.
- **Known issues:** Flutter doctor reports missing Android command-line tools/licenses; Chrome and Windows tooling are available.
