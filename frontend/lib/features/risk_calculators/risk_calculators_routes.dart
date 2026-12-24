import 'package:go_router/go_router.dart';

import '../../../core/routing/route_names.dart';
import 'screens/risk_calculators_screen.dart';

final List<RouteBase> riskCalculatorsRoutes = <RouteBase>[
  GoRoute(
    path: RouteNames.riskCalculators,
    builder: (context, state) => const RiskCalculatorsScreen(),
  ),
];
