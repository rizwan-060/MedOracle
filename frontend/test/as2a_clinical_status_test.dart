import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medoracle/core/routing/route_names.dart';
import 'package:medoracle/core/theme/app_theme.dart';
import 'package:medoracle/features/dashboard/screens/home_dashboard_screen.dart';
import 'package:medoracle/features/intake/screen/step2b_medications_and_family_history.dart';
import 'package:medoracle/features/intake/screen/step_2_medication_and_family_history.dart';

Widget _buildRouterApp({
  String initialLocation = RouteNames.step2ClinicalStatus,
}) {
  final GoRouter router = GoRouter(
    initialLocation: initialLocation,
    routes: <RouteBase>[
      GoRoute(
        path: RouteNames.dashboard,
        builder: (BuildContext context, GoRouterState state) =>
            const HomeDashboardScreen(),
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
    ],
  );

  return ProviderScope(
    child: MaterialApp.router(
      theme: AppTheme.light,
      routerConfig: router,
    ),
  );
}

void main() {
  testWidgets(
    'AS2A supports filtered suggestions, manual custom condition entry, and gates Continue until Done adding',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_buildRouterApp());
      await tester.pumpAndSettle();

      // Initially in empty state: Continue to medications must be disabled.
      await tester.tap(find.text('Continue to medications'));
      await tester.pumpAndSettle();
      expect(find.byType(Step2MedicationAndFamilyHistoryScreen), findsOneWidget);

      // Focus and type to filter suggestions.
      final Finder searchField = find.byType(TextField);
      await tester.tap(searchField);
      await tester.pumpAndSettle();
      await tester.enterText(searchField, 'asth');
      await tester.pumpAndSettle();

      expect(find.text('Asthma'), findsOneWidget);
      expect(find.text('Hypertension'), findsNothing);

      await tester.tap(find.text('Asthma'));
      await tester.pumpAndSettle();

      // Now in adding state with 1 condition card: Continue must STILL be disabled.
      expect(find.text('Asthma'), findsOneWidget);
      await tester.tap(find.text('Continue to medications'));
      await tester.pumpAndSettle();
      expect(find.byType(Step2MedicationAndFamilyHistoryScreen), findsOneWidget);

      // Typing an unmatched custom condition in adding state reveals explicit Add row.
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Migraine aura');
      await tester.pumpAndSettle();

      expect(find.text('Add "Migraine aura"'), findsOneWidget);
      await tester.tap(find.text('Add "Migraine aura"'));
      await tester.pumpAndSettle();

      expect(find.text('Migraine aura'), findsOneWidget);

      // Still disabled before tapping Done adding.
      await tester.tap(find.text('Continue to medications'));
      await tester.pumpAndSettle();
      expect(find.byType(Step2MedicationAndFamilyHistoryScreen), findsOneWidget);

      // Tapping Done adding enters done view and enables Continue without mandatory extras.
      await tester.tap(find.text('Done adding'));
      await tester.pumpAndSettle();
      expect(find.text('2 Health conditions added'), findsOneWidget);

      await tester.tap(find.text('Continue to medications'));
      await tester.pumpAndSettle();
      expect(
        find.byType(Step2BMedicationsAndFamilyHistoryScreen),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'AS2A adapts dynamically to keyboard viewInsets across search and bottom sheets and shows expanded notes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_buildRouterApp());
      await tester.pumpAndSettle();

      // Verify Scaffold avoids bottom inset resize = true.
      final Scaffold scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.resizeToAvoidBottomInset, isTrue);

      // Simulate soft keyboard opening during condition search.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'POTS');
      await tester.pumpAndSettle();

      final Rect manualRowRect =
          tester.getRect(find.text('Add "POTS"'));
      expect(manualRowRect.bottom <= 844 - 300, isTrue);

      // Submit via manual row, finish adding, and dismiss keyboard.
      await tester.tap(find.text('Add "POTS"'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done adding'));
      await tester.pumpAndSettle();

      // Open Past surgery sheet with keyboard open.
      await tester.tap(find.text('Past surgery'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      final Rect addBtnRect = tester.getRect(find.text('Add'));
      expect(addBtnRect.bottom <= 844 - 300, isTrue);

      await tester.enterText(find.byType(TextField).last, 'Appendectomy');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.text('Appendectomy'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      // Open Known allergies sheet with keyboard open.
      await tester.tap(find.text('Known allergies'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      final Rect allergyAddBtnRect = tester.getRect(find.text('Add'));
      expect(allergyAddBtnRect.bottom <= 844 - 300, isTrue);

      await tester.enterText(find.byType(TextField).last, 'Penicillin');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.text('Penicillin'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      // Open Additional notes sheet with keyboard open and verify notes remain visible & expanded after saving.
      await tester.tap(
        find.textContaining('Add additional notes', findRichText: true),
      );
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      final Rect notesDoneRect = tester.getRect(find.text('Done'));
      expect(notesDoneRect.bottom <= 844 - 300, isTrue);

      const String writtenNote =
          'Blood pressure fluctuates in the evening; worse after salty meals and poor sleep.';
      await tester.enterText(find.byType(TextField).last, writtenNote);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      // Note should appear expanded and readable in the done view.
      expect(find.text('Additional notes'), findsOneWidget);
      expect(find.text(writtenNote), findsOneWidget);
    },
  );

  testWidgets(
    'AS2A Back button navigates to Dashboard',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_buildRouterApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeDashboardScreen), findsOneWidget);
    },
  );
}
