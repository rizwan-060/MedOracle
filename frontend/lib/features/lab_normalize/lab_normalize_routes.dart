import 'package:go_router/go_router.dart';

import '../../../core/routing/route_names.dart';
import 'screens/lab_normalize_screen.dart';

final List<RouteBase> labNormalizeRoutes = <RouteBase>[
  GoRoute(
    path: RouteNames.labNormalize,
    builder: (context, state) => const LabNormalizeScreen(),
  ),
];
