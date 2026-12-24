# Trajectory History

- **Branch:** `frontend/trajectory-history`
- **Screen:** `/trajectory-history`, linked from the Profile tools menu.
- **Endpoints:** `GET /trajectory/history`; `GET /trajectory/{forecast_id}`; `GET /trajectory/compare/{forecast_id_a}/{forecast_id_b}`; `POST /trajectory/{forecast_id}/observations`.
- **Implemented:** History and forecast detail views, comparison of two saved forecasts, and validated observation entry for outcome label, observed risk, and notes. Signed-out, empty, loading, retry, and API error states are supported.
- **Files changed outside this module:** `lib/core/routing/app_router.dart`; `lib/features/patient_profile/screens/patient_profile_screen.dart`.
- **Automated tests:** `test/features/trajectory_history/trajectory_history_test.dart` (mock HTTP); scoped analysis passed.
- **Manual testing:** Not performed.
- **Real backend testing:** Not performed.
- **Known issues:** Flutter doctor reports missing Android command-line tools/licenses; Chrome and Windows tooling are available.
