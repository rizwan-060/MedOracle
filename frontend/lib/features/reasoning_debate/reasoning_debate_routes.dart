import 'package:go_router/go_router.dart';

import '../../../core/routing/route_names.dart';
import 'screens/reasoning_debate_screen.dart';

final List<RouteBase> reasoningDebateRoutes = <RouteBase>[
  GoRoute(
    path: RouteNames.reasoningDebate,
    builder: (context, state) => const ReasoningDebateScreen(),
  ),
];
