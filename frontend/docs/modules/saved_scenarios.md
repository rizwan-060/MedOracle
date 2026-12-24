# Module 3: `saved_scenarios`

- **Branch:** `frontend/saved-scenarios`
- **Base:** `frontend/health-records`
- **Backend testing:** Not tested against the real backend (mock tests only).

## Screens
- `SavedScenariosScreen` (`/saved-scenarios`): list saved counterfactual simulations, inspect horizon/intervention details in modal sheet, confirm delete.

## Endpoints
- `GET /api/v1/counterfactual/scenarios`
- `GET /api/v1/counterfactual/scenarios/{scenario_id}`
- `DELETE /api/v1/counterfactual/scenarios/{scenario_id}`

## Files changed outside `lib/features/saved_scenarios/`
- `frontend/lib/core/routing/app_router.dart` (included `savedScenariosRoutes`)

## Tested automatically
- `flutter analyze --no-pub` on Module 3 + `app_router.dart`: **0 issues**
- `flutter test --no-pub test/features/saved_scenarios/saved_scenarios_test.dart`: **3/3 passed**

## Known problems
- Not tested against the real backend.
