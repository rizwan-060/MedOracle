import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/dashboard/screens/home_dashboard_screen.dart';
import '../../features/doctors/screens/doctor_recommendation_screen.dart';
import '../../features/intake_wizard/screens/clinical_status_screen.dart';
import '../../features/intake_wizard/screens/first_assessment_screen.dart';
import '../../features/intake_wizard/screens/labs_vitals_screen.dart';
import '../../features/intake_wizard/screens/medications_family_screen.dart';
import '../../features/intake_wizard/screens/review_confirm_screen.dart';
import '../../features/intake_wizard/screens/risk_trajectory_screen.dart';
import '../../features/intake_wizard/screens/symptoms_screen.dart';
import '../../features/assessment/screens/assessment_main_finding_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/simulation/screens/simulate_lifestyle_screen.dart';
import '../../features/splash/screens/splash_screen.dart';
import 'route_names.dart';

/// Application router.
///
/// The intake flow is a linear 5-step wizard; each step is its own route so the
/// navigation stack survives back/forward gestures and deep links.
///
/// Submitting the wizard hands over to the results flow, which is wired the
/// same way:
///
/// ```text
/// /home              --Start New Assessment-->  /intake/step-1
/// /intake/step-5  --Submit Assessment-->  /results/reports
/// /results/reports --How sure we are-->      /results/reasoning
/// /results/reports --View risk trajectory--> /results/trajectory
/// /results/reasoning --View risk trajectory--> /results/trajectory
/// /results/trajectory --Find a cardiologist--> /results/care-finder
/// /results/*        --Back to results-->      /results/reports
/// /results/reports --Done / Close-->          /home
/// ```
GoRouter createAppRouter() {
  return GoRouter(
    initialLocation: RouteNames.splash,
    routes: <RouteBase>[
      // --- Splash & Onboarding ----------------------------------------------
      GoRoute(
        path: RouteNames.splash,
        builder: (BuildContext context, GoRouterState state) =>
            const SplashScreen(),
      ),

      // --- Home hub -----------------------------------------------------------
      GoRoute(
        path: RouteNames.home,
        builder: (BuildContext context, GoRouterState state) =>
            const HomeDashboardScreen(),
      ),

      // --- Intake wizard ----------------------------------------------------
      GoRoute(
        path: RouteNames.onboarding,
        builder: (BuildContext context, GoRouterState state) =>
            const OnboardingScreen(),
      ),

      // --- Auth -------------------------------------------------------------
      GoRoute(
        path: RouteNames.auth,
        builder: (BuildContext context, GoRouterState state) =>
            const AuthScreen(),
      ),


      // --- Home Dashboard ---------------------------------------------------
      GoRoute(
        path: RouteNames.dashboard,
        builder: (BuildContext context, GoRouterState state) =>
            const HomeDashboardScreen(),
      ),
      GoRoute(
        path: '/home',
        redirect: (BuildContext context, GoRouterState state) =>
            RouteNames.dashboard,
      ),

      // --- Intake wizard ----------------------------------------------------
      GoRoute(
        path: RouteNames.step1Profile,
        builder: (BuildContext context, GoRouterState state) =>
            const ProfileScreen(),
      ),
      GoRoute(
        path: RouteNames.step2Clinical,
        builder: (BuildContext context, GoRouterState state) =>
            const ClinicalStatusScreen(),
      ),
      GoRoute(
        path: RouteNames.step2Medications,
        builder: (BuildContext context, GoRouterState state) =>
            const MedicationsFamilyScreen(),
      ),
      GoRoute(
        path: RouteNames.step3Symptoms,
        builder: (BuildContext context, GoRouterState state) =>
            const SymptomsScreen(),
      ),
      GoRoute(
        path: RouteNames.step4Labs,
        builder: (BuildContext context, GoRouterState state) =>
            const LabsVitalsScreen(),
      ),
      GoRoute(
        path: RouteNames.step5Review,
        builder: (BuildContext context, GoRouterState state) =>
            const ReviewConfirmScreen(),
      ),

      // --- Results flow -----------------------------------------------------
      GoRoute(
        path: RouteNames.resultsRoot,
        redirect: (BuildContext context, GoRouterState state) =>
            RouteNames.resultsReports,
      ),
      GoRoute(
        path: RouteNames.resultsReports,
        builder: (BuildContext context, GoRouterState state) =>
            AssessmentMainFindingScreen(
          onTrajectoryAction: () => context.push(RouteNames.resultsTrajectory),
          onReasoningAction: () => context.push(RouteNames.resultsReasoning),
          onClose: () => context.go(RouteNames.home),
        ),
      ),
      GoRoute(
        path: RouteNames.resultsReasoning,
        builder: (BuildContext context, GoRouterState state) =>
            FirstAssessmentScreen(
          onPrimaryAction: () => context.push(RouteNames.resultsTrajectory),
          onSecondaryAction: () => context.go(RouteNames.resultsReports),
          onClose: () => context.go(RouteNames.resultsReports),
        ),
      ),
      GoRoute(
        path: RouteNames.resultsTrajectory,
        builder: (BuildContext context, GoRouterState state) =>
            RiskTrajectoryScreen(
          onPrimaryAction: () => context.push(RouteNames.resultsCareFinder),
          onSecondaryAction: () => context.go(RouteNames.resultsReports),
          onClose: () => context.go(RouteNames.resultsReports),
        ),
      ),
      GoRoute(
        path: RouteNames.resultsCareFinder,
        builder: (BuildContext context, GoRouterState state) =>
            DoctorRecommendationScreen(
          onBack: () => context.go(RouteNames.resultsTrajectory),
        ),
      ),
    ],
  );
}
