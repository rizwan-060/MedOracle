# Module 1: `patient_profile`

- **Branch:** `frontend/patient-profile`
- **Base:** `origin/frontend-backend-connectivity-edits`
- **Backend testing:** Not tested against the real backend (mock tests only — Python/Docker/backend not available on this laptop).

## Screens
- `PatientProfileScreen` (`/profile`): view and edit biometric/lifestyle profile, sign-out button, unsaved-changes confirmation, and navigation menu for all other frontend modules.

## Endpoints
- `GET /api/v1/patient/profile`
- `PUT /api/v1/patient/profile`

## Files changed outside `lib/features/patient_profile/`
- `frontend/lib/core/widgets/module_state_views.dart` (shared loading, empty, signed-out, error, card, field decoration, and API error formatter)
- `frontend/lib/core/routing/route_names.dart` (added route constants for feature modules)
- `frontend/lib/core/routing/app_router.dart` (included `patientProfileRoutes`)
- `frontend/lib/features/dashboard/screens/home_dashboard_screen.dart` (wired Profile tab to `/profile`)

## Tested automatically
- `flutter --no-version-check analyze --no-pub` on Module 1 + edited files: **0 issues**
- `flutter --no-version-check test --no-pub test/features/patient_profile/patient_profile_test.dart`: **4/4 passed** (load & PUT update, empty profile, 500 error, signed-out state)

## Tested manually
- Not tested interactively against live backend.

## Known problems
- Not tested against the real backend.
- `flutter pub get` printed a Windows symlink `ERROR_ACCESS_DENIED` warning for `audioplayers_windows` (Developer Mode required for Windows plugin symlinks); Dart analysis and tests are unaffected.
