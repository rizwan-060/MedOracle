import 'package:go_router/go_router.dart';

import '../../../core/routing/route_names.dart';
import 'screens/patient_profile_screen.dart';

final List<RouteBase> patientProfileRoutes = <RouteBase>[
  GoRoute(
    path: RouteNames.profile,
    builder: (context, state) => const PatientProfileScreen(),
  ),
];
