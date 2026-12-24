import 'package:go_router/go_router.dart';

import '../../../core/routing/route_names.dart';
import 'screens/saved_scenarios_screen.dart';

final List<RouteBase> savedScenariosRoutes = <RouteBase>[
  GoRoute(
    path: RouteNames.savedScenarios,
    builder: (context, state) => const SavedScenariosScreen(),
  ),
];
