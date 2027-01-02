import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../features/assessment/screens/assessment_primary_finding_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/signup_screen.dart';
import '../../features/splash/screens/sp1_splash_screen.dart';
import '../../features/onboarding/screens/onboarding_body_screen.dart';
import '../../features/onboarding/screens/onboarding_care_team_screen.dart';
import '../../features/onboarding/screens/onboarding_habits_screen.dart';
import '../../features/onboarding/screens/onboarding_path_screen.dart';
import '../../features/onboarding/screens/onboarding_profile_screen.dart';
import '../../features/onboarding/screens/onboarding_welcome_screen.dart';
import '../../features/dashboard/screens/home_dashboard_screen.dart';
import '../../features/doctors/screens/doctor_recommendation_screen.dart';
import '../../features/assessment/screens/assessment_ai_reasoning_consensus_screen.dart';
import '../../features/intake/screen/step2b_medications_and_family_history.dart';
import '../../features/intake/screen/step3_symptoms.dart';
import '../../features/intake/screen/step4_labs_and_vitals.dart';
import '../../features/intake/screen/step5_review_and_confirm.dart';
import '../../features/intake/screen/step_2_medication_and_family_history.dart';
import '../../features/assessment/screens/rs2_trajectory_what_if_screen.dart';
import '../../features/health_records/health_records_routes.dart';
import '../../features/lab_normalize/lab_normalize_routes.dart';
import '../../features/patient_profile/patient_profile_routes.dart';
import '../../features/risk_calculators/risk_calculators_routes.dart';
import '../../features/saved_scenarios/saved_scenarios_routes.dart';
import '../../features/reasoning_debate/reasoning_debate_routes.dart';
import '../../features/trajectory_history/trajectory_history_routes.dart';
import '../../features/developer_tools/developer_tools_routes.dart';
import 'route_names.dart';

/// Application router.
///
/// Splash is the entry point at `/splash` and continues to
/// `/onboarding/welcome`; onboarding's final step routes to `/signup`.
/// Authentication remains available at `/login`, routing forward to
/// `/dashboard`. Both `/` and `/splash` open the splash screen, `/onboarding`
/// redirects to `/onboarding/welcome`, while `/auth` redirects to `/login`.
///
/// Intake wizard:
/// ```text
/// /dashboard         --Start New Assessment-->  /intake/step-1
/// /intake/step-1     --Next-->                 /intake/step-2
/// /intake/step-2     --Next-->                 /intake/step-3
/// /intake/step-3     --Next-->                 /intake/step-4
/// /intake/step-4     --Next-->                 /intake/step-5
/// /intake/step-5     --Submit Assessment-->    /results/reports
/// ```
///
/// Results & exploration:
/// ```text
/// /results/reports   --View trajectory-->      /results/trajectory
/// /results/reports   --AI Reasoning-->         /results/reasoning
/// /results/reports   --Done / Close-->         /dashboard
/// /results/reasoning --Back to results-->      /results/reports
/// /results/reasoning --View trajectory-->      /results/trajectory
/// /results/trajectory--Back to results-->      /results/reports or pop
/// /results/care-finder--Back-->                /results/reports or /dashboard
/// ```
GoRouter createAppRouter() {
  return GoRouter(
    initialLocation: RouteNames.splash,
    routes: <RouteBase>[
      // --- Splash -----------------------------------------------------------
      GoRoute(
        path: '/',
        redirect: (BuildContext context, GoRouterState state) =>
            RouteNames.splash,
      ),
      GoRoute(
        path: RouteNames.splash,
        builder: (BuildContext context, GoRouterState state) =>
            Sp1SplashScreen(
              onContinue: () => context.go(RouteNames.onboardingWelcome),
            ),
      ),

      // --- Onboarding -------------------------------------------------------
      GoRoute(
        path: RouteNames.onboardingRoot,
        redirect: (BuildContext context, GoRouterState state) =>
            RouteNames.onboardingWelcome,
      ),
      GoRoute(
        path: RouteNames.onboardingWelcome,
        builder: (BuildContext context, GoRouterState state) =>
            const OnboardingWelcomeScreen(),
      ),
      GoRoute(
        path: RouteNames.onboardingCareTeam,
        builder: (BuildContext context, GoRouterState state) =>
            const OnboardingCareTeamScreen(),
      ),
      GoRoute(
        path: RouteNames.onboardingProfile,
        builder: (BuildContext context, GoRouterState state) =>
            const OnboardingProfileScreen(),
      ),
      GoRoute(
        path: RouteNames.onboardingBody,
        builder: (BuildContext context, GoRouterState state) =>
            const OnboardingBodyScreen(),
      ),
      GoRoute(
        path: RouteNames.onboardingHabits,
        builder: (BuildContext context, GoRouterState state) =>
            const OnboardingHabitsScreen(),
      ),
      GoRoute(
        path: RouteNames.onboardingPath,
        builder: (BuildContext context, GoRouterState state) =>
            const OnboardingPathScreen(),
      ),

      // --- Auth -------------------------------------------------------------
      GoRoute(
        path: '/auth',
        redirect: (BuildContext context, GoRouterState state) =>
            RouteNames.login,
      ),
      GoRoute(
        path: RouteNames.login,
        builder: (BuildContext context, GoRouterState state) =>
            const LoginScreen(),
      ),
      GoRoute(
        path: RouteNames.signup,
        builder: (BuildContext context, GoRouterState state) =>
            const SignUpScreen(),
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
        path: RouteNames.step1Clinical,
        builder: (BuildContext context, GoRouterState state) =>
            const Step2MedicationAndFamilyHistoryScreen(),
      ),
      GoRoute(
        path: '/intake/step-2a',
        redirect: (BuildContext context, GoRouterState state) =>
            RouteNames.step2Medications,
      ),
      GoRoute(
        path: RouteNames.step2Medications,
        builder: (BuildContext context, GoRouterState state) =>
            const Step2MedicationAndFamilyHistoryScreen(),
      ),
      GoRoute(
        path: RouteNames.step2ClinicalStatus,
        builder: (BuildContext context, GoRouterState state) =>
            const Step2MedicationAndFamilyHistoryScreen(),
      ),
      GoRoute(
        path: RouteNames.step2b,
        builder: (BuildContext context, GoRouterState state) =>
            const Step2BMedicationsAndFamilyHistoryScreen(),
      ),
      GoRoute(
        path: RouteNames.step2bShort,
        redirect: (BuildContext context, GoRouterState state) =>
            RouteNames.step2b,
      ),
      GoRoute(
        path: RouteNames.step3Symptoms,
        builder: (BuildContext context, GoRouterState state) =>
            const SymptomsReviewScreen(),
      ),
      GoRoute(
        path: RouteNames.step4Labs,
        builder: (BuildContext context, GoRouterState state) =>
            const LabsAndVitalsScreen(),
      ),
      GoRoute(
        path: RouteNames.step5Review,
        builder: (BuildContext context, GoRouterState state) =>
            const ReviewAndConfirmScreen(),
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
              onTrajectoryAction: () =>
                  context.push(RouteNames.resultsTrajectory),
              onReasoningAction: () =>
                  context.push(RouteNames.resultsReasoning),
              onCareFinderAction: () =>
                  context.push(RouteNames.resultsCareFinder),
              onClose: () => context.canPop()
                  ? context.pop()
                  : context.go(RouteNames.step5Review),
            ),
      ),
      GoRoute(
        path: RouteNames.resultsReasoning,
        builder: (BuildContext context, GoRouterState state) =>
            FirstAssessmentScreen(
              onSecondaryAction: () => context.go(RouteNames.resultsReports),
              onClose: () => context.go(RouteNames.resultsReports),
            ),
      ),
      GoRoute(
        path: RouteNames.resultsTrajectory,
        builder: (BuildContext context, GoRouterState state) =>
            Rs2TrajectoryWhatIfScreen(
              onClose: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(RouteNames.resultsReports);
                }
              },
              onSaved: () => context.go(RouteNames.dashboard),
            ),
      ),
      GoRoute(
        path: RouteNames.resultsCareFinder,
        builder: (BuildContext context, GoRouterState state) =>
            DoctorRecommendationScreen(
              backLabel: context.canPop() ? 'Back' : 'Back to Dashboard',
              onBack: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(RouteNames.dashboard);
                }
              },
            ),
      ),

      // --- Feature modules --------------------------------------------------
      ...patientProfileRoutes,
      ...healthRecordsRoutes,
      ...savedScenariosRoutes,
      ...riskCalculatorsRoutes,
      ...labNormalizeRoutes,
      ...reasoningDebateRoutes,
      ...trajectoryHistoryRoutes,
      if (kDebugMode) ...developerToolsRoutes,
    ],
  );
}
