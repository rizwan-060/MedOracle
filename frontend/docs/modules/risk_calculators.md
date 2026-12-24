# Module 4: `risk_calculators`

- **Branch:** `frontend/risk-calculators`
- **Base:** `frontend/saved-scenarios`
- **Backend testing:** Not tested against the real backend (mock tests only).

## Screens
- `RiskCalculatorsScreen` (`/risk-calculators`): tabbed forms for Heart (Framingham), Diabetes (FINDRISC), and Kidney (CKD-EPI 2021) with schema-matched validation, result cards, and "This is not a diagnosis" disclaimer.

## Endpoints
- `POST /api/v1/risk/cardiovascular`
- `POST /api/v1/risk/diabetes`
- `POST /api/v1/risk/kidney`

## Files changed outside `lib/features/risk_calculators/`
- `frontend/lib/core/routing/app_router.dart` (included `riskCalculatorsRoutes`)

## Tested automatically
- `flutter analyze --no-pub` on Module 4 + `app_router.dart`: **0 issues**
- `flutter test --no-pub test/features/risk_calculators/risk_calculators_test.dart`: **3/3 passed**

## Known problems
- Not tested against the real backend.
