import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medoracle/core/routing/app_router.dart';
import 'package:medoracle/core/routing/route_names.dart';
import 'package:medoracle/features/assessment/screens/assessment_primary_finding_screen.dart';
import 'package:medoracle/features/dashboard/models/dashboard_models.dart';
import 'package:medoracle/features/dashboard/providers/dashboard_providers.dart';
import 'package:medoracle/features/dashboard/screens/home_dashboard_screen.dart';

void main() {
  const Size phone = Size(390, 844);

  Future<void> setPhone(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<GoRouter> pumpDashboard(
    WidgetTester tester, {
    bool withSampleResult = false,
  }) async {
    final GoRouter router = createAppRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: withSampleResult
            ? [
                dashboardUserProvider.overrideWithValue(
                  const DashboardUser(firstName: 'Hafsa'),
                ),
                latestRiskResultProvider.overrideWithValue(
                  const DashboardRiskResult(
                    score: 24,
                    condition: 'Coronary Artery Disease Risk',
                    urgency: DashboardRiskUrgency.high,
                  ),
                ),
                recentAssessmentsProvider.overrideWithValue(
                  <DashboardAssessment>[
                    DashboardAssessment(
                      title: 'Type 2 Diabetes Check',
                      date: DateTime(2026, 10, 15),
                      status: DashboardAssessmentStatus.completed,
                    ),
                  ],
                ),
              ]
            : const [],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    // Let the mock profile load finish before leaving Step 1.
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    router.go(RouteNames.home);
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('dashboard renders clean empty state before any assessment',
      (WidgetTester tester) async {
    await setPhone(tester, phone);
    await pumpDashboard(tester);

    expect(find.byType(HomeDashboardScreen), findsOneWidget);
    expect(find.text('Hello, there'), findsOneWidget);
    expect(find.text('LATEST RESULT'), findsOneWidget);
    expect(find.text('No assessment yet'), findsOneWidget);
    expect(find.text('Start Assessment'), findsOneWidget);
    expect(find.text('Quick actions'), findsOneWidget);
    expect(find.text('Start New Assessment'), findsOneWidget);
    expect(find.text('Simulate Lifestyle'), findsOneWidget);
    expect(find.text('Find Specialists'), findsOneWidget);
    expect(find.text('Recent assessments'), findsOneWidget);
    expect(find.text('No assessments yet'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Doctors'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('start new assessment routes to the Profile step',
      (WidgetTester tester) async {
    await setPhone(tester, phone);
    final GoRouter router = await pumpDashboard(tester);

    await tester.tap(find.text('Start New Assessment'));
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path,
        RouteNames.step1Clinical);
  });

  testWidgets('view full report routes to the main finding',
      (WidgetTester tester) async {
    await setPhone(tester, phone);
    final GoRouter router = await pumpDashboard(tester, withSampleResult: true);

    await tester.tap(find.text('View Full Report'));
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path,
        RouteNames.resultsReports);
    expect(find.byType(AssessmentMainFindingScreen), findsOneWidget);
    expect(find.text('Main finding'), findsOneWidget);
  });

  testWidgets('dashboard survives a small viewport', (WidgetTester tester) async {
    await setPhone(tester, const Size(360, 640));
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: HomeDashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(HomeDashboardScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
