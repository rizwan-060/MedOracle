import 'package:go_router/go_router.dart';

import '../../../core/routing/route_names.dart';
import 'screens/developer_tools_screen.dart';

final List<RouteBase> developerToolsRoutes = <RouteBase>[
  GoRoute(
    path: RouteNames.developerTools,
    builder: (context, state) => const DeveloperToolsScreen(),
  ),
];
