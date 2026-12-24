# Module 2: `health_records`

- **Branch:** `frontend/health-records`
- **Base:** `frontend/patient-profile`
- **Backend testing:** Not tested against the real backend (mock tests only).

## Screens
- `HealthRecordsScreen` (`/health-records`): tabbed view for Medical History, Symptom Reports, and Lab Results with detail bottom sheet, confirmed delete, and "Pre-fill intake" for labs.

## Endpoints
- `GET /api/v1/medical-history/`
- `GET /api/v1/symptoms/`, `GET /api/v1/symptoms/{report_id}`, `DELETE /api/v1/symptoms/{report_id}`
- `GET /api/v1/laboratory/`, `GET /api/v1/laboratory/{lab_id}`, `DELETE /api/v1/laboratory/{lab_id}`

## Files changed outside `lib/features/health_records/`
- `frontend/lib/core/routing/app_router.dart` (included `healthRecordsRoutes`)
- `frontend/lib/features/dashboard/screens/home_dashboard_screen.dart` (wired History tab to `/health-records`)

## Tested automatically
- `flutter analyze --no-pub` on Module 2 + edited files: **0 issues** (fixed 2 `unnecessary_underscores` infos)
- `flutter test --no-pub test/features/health_records/health_records_test.dart`: **4/4 passed**

## Known problems
- Not tested against the real backend.
