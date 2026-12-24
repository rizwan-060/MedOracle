import 'package:go_router/go_router.dart';

import '../../../core/routing/route_names.dart';
import 'screens/health_records_screen.dart';

final List<RouteBase> healthRecordsRoutes = <RouteBase>[
  GoRoute(
    path: RouteNames.healthRecords,
    builder: (context, state) => const HealthRecordsScreen(),
  ),
];
