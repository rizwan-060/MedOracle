# Module 5: `lab_normalize`

- **Branch:** `frontend/lab-normalize`
- **Base:** `frontend/risk-calculators`
- **Backend testing:** Not tested against the real backend (mock tests only).

## Screens
- `LabNormalizeScreen` (`/lab-normalize`): paste lab rows, preview normalized values, confirm before saving to `/api/v1/laboratory/`. No file upload or OCR.

## Endpoints
- `POST /api/v1/laboratory/biomarkers/normalize`
- `POST /api/v1/laboratory/` (only after user confirms)

## Files changed outside `lib/features/lab_normalize/`
- `frontend/lib/core/routing/app_router.dart` (included `labNormalizeRoutes`)

## Tested automatically
- `flutter analyze --no-pub` on Module 5 + `app_router.dart`: **0 issues**
- `flutter test --no-pub test/features/lab_normalize/lab_normalize_test.dart`: **3/3 passed**

## Known problems
- Not tested against the real backend.
