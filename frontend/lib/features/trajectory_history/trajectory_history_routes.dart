import 'package:go_router/go_router.dart';

import '../../../core/routing/route_names.dart';
import 'screens/trajectory_history_screen.dart';

final List<RouteBase> trajectoryHistoryRoutes = <RouteBase>[
  GoRoute(
    path: RouteNames.trajectoryHistory,
    builder: (context, state) => const TrajectoryHistoryScreen(),
  ),
];
