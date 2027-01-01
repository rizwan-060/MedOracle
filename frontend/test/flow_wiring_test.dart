import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medoracle/core/routing/app_router.dart';
import 'package:medoracle/core/routing/route_names.dart';
import 'package:medoracle/features/assessment/screens/assessment_ai_reasoning_consensus_screen.dart';
import 'package:medoracle/features/assessment/screens/assessment_primary_finding_screen.dart';
import 'package:medoracle/features/assessment/screens/rs2_trajectory_what_if_screen.dart';
import 'package:medoracle/features/dashboard/screens/home_dashboard_screen.dart';
import 'package:medoracle/features/doctors/screens/doctor_recommendation_screen.dart';
import 'package:medoracle/features/intake/screen/step2b_medications_and_family_history.dart';
import 'package:medoracle/features/intake/screen/step3_symptoms.dart';
import 'package:medoracle/features/intake/screen/step4_labs_and_vitals.dart';
import 'package:medoracle/features/intake/screen/step5_review_and_confirm.dart';
import 'package:medoracle/features/intake/screen/step_2_medication_and_family_history.dart';
import 'package:medoracle/features/splash/screens/sp1_splash_screen.dart';

void main() {
  const Size phone = Size(390, 844);

  Future<void> setPhone(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Widget withScope(Widget child) =>
      ProviderScope(child: MaterialApp(home: child));

  testWidgets('intake wizard walks Steps 2A-5 and submits into the results',
      (WidgetTester tester) async {
    await setPhone(tester, phone);

    final GoRouter router = createAppRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    // Let the mock profile load finish before leaving Step 1.
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(router.routeInformationProvider.value.uri.path, RouteNames.splash);
    expect(find.byType(Sp1SplashScreen), findsOneWidget);

    await tapAndSettle(tester, find.byType(Sp1SplashScreen));
    expect(router.routeInformationProvider.value.uri.path,
        RouteNames.onboardingWelcome);
    router.go(RouteNames.step1Clinical);
    await tester.pumpAndSettle();

    // Step 2A - Clinical Status
    router.go(RouteNames.step2Clinical);
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text("I don't have any"));
    await tapAndSettle(tester, find.text('Continue to medications'));

    // Step 2B - Medications & Family
    expect(router.routeInformationProvider.value.uri.path,
        RouteNames.step2b);
    await tapAndSettle(tester, find.text('Next: Symptoms'));

    // Step 3 - Symptoms
    expect(router.routeInformationProvider.value.uri.path,
        RouteNames.step3Symptoms);
    await tapAndSettle(tester, find.text('Next: Labs & Vitals'));

    // Step 4 - Labs & Vitals
    expect(router.routeInformationProvider.value.uri.path,
        RouteNames.step4Labs);
    await tapAndSettle(tester, find.text('Next: Review & Confirm'));

    // Step 5 - Review & Confirm
    expect(router.routeInformationProvider.value.uri.path,
        RouteNames.step5Review);
    await tapAndSettle(tester, find.text('Submit Assessment'));

    // Submission lands on Screen 6A, the main finding.
    expect(router.routeInformationProvider.value.uri.path,
        RouteNames.resultsReports);
    expect(find.text('Main finding'), findsOneWidget);
    expect(find.text('View risk trajectory'), findsOneWidget);
  });

  testWidgets('results flow is fully navigable', (WidgetTester tester) async {
    await setPhone(tester, phone);

    final GoRouter router = createAppRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 600));

    // Screen 6A (main finding) -> RS2 trajectory + what-if.
    router.go(RouteNames.resultsReports);
    await tester.pumpAndSettle();
    expect(find.byType(AssessmentMainFindingScreen), findsOneWidget);
    await tapAndSettle(tester, find.text('View risk trajectory'));
    expect(find.byType(Rs2TrajectoryWhatIfScreen), findsOneWidget);
    expect(find.text('Your next 12 months'), findsOneWidget);
    expect(find.text('Pick a habit to start'), findsOneWidget);

    // Care finder stays reachable from the results flow.
    router.push(RouteNames.resultsCareFinder);
    await tester.pumpAndSettle();
    expect(find.byType(DoctorRecommendationScreen), findsOneWidget);
    expect(find.text('CARE NEAR YOU'), findsOneWidget);

    // Back to RS2.
    await tapAndSettle(tester, find.text('Back'));
    expect(find.byType(Rs2TrajectoryWhatIfScreen), findsOneWidget);

    // Back arrow on RS2 -> back to Screen 6A (since pushed from RS1).
    await tapAndSettle(tester, find.byIcon(Icons.chevron_left));
    expect(find.byType(AssessmentMainFindingScreen), findsOneWidget);
    expect(find.text('Main finding'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path,
        RouteNames.resultsReports);

    // Done returns to the home dashboard.
    await tapAndSettle(tester, find.text('Done'));
    expect(router.routeInformationProvider.value.uri.path,
        RouteNames.home);
    expect(find.byType(HomeDashboardScreen), findsOneWidget);

    // Dashboard "Simulate Lifestyle" now opens RS2 directly.
    await tapAndSettle(tester, find.text('Simulate Lifestyle'));
    expect(find.byType(Rs2TrajectoryWhatIfScreen), findsOneWidget);
    expect(find.text('Your next 12 months'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(HomeDashboardScreen), findsOneWidget);

    // The explainable AI screen stays reachable on its own route.
    router.go(RouteNames.resultsReasoning);
    await tester.pumpAndSettle();
    expect(find.byType(FirstAssessmentScreen), findsOneWidget);
    expect(find.text('HOW OUR AI REACHED THIS RESULT'), findsOneWidget);

    // Primary CTA -> RS2, pushed on top of the reasoning screen.
    await tapAndSettle(tester, find.text('View risk trajectory'));
    expect(find.byType(Rs2TrajectoryWhatIfScreen), findsOneWidget);
    expect(find.text('Your next 12 months'), findsOneWidget);

    // The pushed page keeps the reasoning screen on the stack.
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(FirstAssessmentScreen), findsOneWidget);
  });

  testWidgets('main finding opens the explainable AI screen',
      (WidgetTester tester) async {
    await setPhone(tester, phone);

    final GoRouter router = createAppRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 600));

    // The confidence block on Screen 6A is the way in to 6C.
    router.go(RouteNames.resultsReports);
    await tester.pumpAndSettle();
    expect(find.byType(AssessmentMainFindingScreen), findsOneWidget);

    await tapAndSettle(tester, find.text('How sure we are'));
    expect(find.byType(FirstAssessmentScreen), findsOneWidget);
    expect(find.text('HOW OUR AI REACHED THIS RESULT'), findsOneWidget);
  });

  testWidgets('first assessment screen renders', (WidgetTester tester) async {
    await setPhone(tester, phone);
    await tester.pumpWidget(withScope(const FirstAssessmentScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Visual reasoning map'), findsOneWidget);
    expect(find.text('The 3 specialist checks'), findsOneWidget);
    expect(find.text('What our AI debated'), findsOneWidget);
  });

  testWidgets('RS2 trajectory and what-if planner toggles habits and enables CTA',
      (WidgetTester tester) async {
    await setPhone(tester, phone);
    await tester.pumpWidget(withScope(const Rs2TrajectoryWhatIfScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Your next 12 months'), findsOneWidget);
    expect(find.text('Tap a habit to add it'), findsOneWidget);
    expect(find.text('Your first habit goes here…'), findsOneWidget);
    expect(find.text('Pick a habit to start'), findsOneWidget);

    await tapAndSettle(tester, find.text('Quit smoking'));
    expect(find.text('Save my plan'), findsOneWidget);
    expect(find.text('helps a lot'), findsOneWidget);
    expect(find.text('A little lower than today'), findsOneWidget);
  });

  testWidgets('main finding screen renders', (WidgetTester tester) async {
    await setPhone(tester, phone);
    await tester.pumpWidget(withScope(const AssessmentMainFindingScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Main finding'), findsOneWidget);
    expect(find.text('Coronary Artery Disease Risk'), findsOneWidget);
    expect(find.text('How sure we are'), findsOneWidget);
    expect(find.text('Doctor to see'), findsOneWidget);
    expect(find.text('Cardiology'), findsOneWidget);
    expect(find.text('View risk trajectory'), findsOneWidget);
  });

  testWidgets('care finder renders', (WidgetTester tester) async {
    await setPhone(tester, phone);
    await tester.pumpWidget(withScope(const DoctorRecommendationScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Cardiologists near you'), findsOneWidget);
  });

  testWidgets('intake step screens render', (WidgetTester tester) async {
    await setPhone(tester, phone);
    for (final Widget screen in <Widget>[
      const Sp1SplashScreen(),
      const Step2MedicationAndFamilyHistoryScreen(),
      const Step2BMedicationsAndFamilyHistoryScreen(),
      const SymptomsReviewScreen(),
      const LabsAndVitalsScreen(),
      const ReviewAndConfirmScreen(),
    ]) {
      await tester.pumpWidget(withScope(screen));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('screens survive a small viewport', (WidgetTester tester) async {
    await setPhone(tester, const Size(360, 640));
    for (final Widget screen in <Widget>[
      const Sp1SplashScreen(),
      const Step2MedicationAndFamilyHistoryScreen(),
      const Step2BMedicationsAndFamilyHistoryScreen(),
      const SymptomsReviewScreen(),
      const LabsAndVitalsScreen(),
      const ReviewAndConfirmScreen(),
      const FirstAssessmentScreen(),
      const Rs2TrajectoryWhatIfScreen(),
      const AssessmentMainFindingScreen(),
      const DoctorRecommendationScreen(),
    ]) {
      await tester.pumpWidget(withScope(screen));
      await tester.pumpAndSettle();
    }
  });
}
