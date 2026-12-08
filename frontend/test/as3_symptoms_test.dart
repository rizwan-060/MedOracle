import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medoracle/core/routing/route_names.dart';
import 'package:medoracle/core/theme/app_theme.dart';
import 'package:medoracle/features/intake/screen/step3_symptoms.dart';

Widget _buildTestApp() {
  final GoRouter router = GoRouter(
    initialLocation: RouteNames.step3Symptoms,
    routes: <RouteBase>[
      GoRoute(
        path: RouteNames.step3Symptoms,
        builder: (BuildContext context, GoRouterState state) =>
            const SymptomsReviewScreen(),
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
    'AS3 symptoms search bar has no nested inner box and keeps filtering and manual add intact',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      final Finder searchFieldFinder = find.widgetWithText(
        TextField,
        'Search symptoms...',
      );
      final TextField searchField = tester.widget<TextField>(searchFieldFinder);
      final InputDecoration? decoration = searchField.decoration;

      expect(decoration?.filled, isFalse);
      expect(decoration?.border, InputBorder.none);
      expect(decoration?.enabledBorder, InputBorder.none);
      expect(decoration?.focusedBorder, InputBorder.none);

      // Search filters suggestions below the bar and manual add appends a chip.
      await tester.enterText(searchFieldFinder, 'fat');
      await tester.pumpAndSettle();
      expect(find.text('Fatigue'), findsOneWidget);

      await tester.enterText(searchFieldFinder, 'Brain fog');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add).first);
      await tester.pumpAndSettle();

      expect(find.text('Brain fog'), findsOneWidget);
    },
  );

  testWidgets(
    'AS3 adjusts for keyboard viewInsets and keeps focused Add trigger input visible above keyboard',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_buildTestApp());
      await tester.pumpAndSettle();

      final Scaffold scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.resizeToAvoidBottomInset, isTrue);

      await tester.ensureVisible(find.text('+ Add trigger'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ Add trigger'));
      await tester.pumpAndSettle();

      // Simulate soft keyboard opening after trigger input opens and gains focus.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      final Finder triggerInputFinder = find.widgetWithText(
        TextField,
        'Add trigger',
      );
      expect(triggerInputFinder, findsOneWidget);

      final Rect triggerRect = tester.getRect(triggerInputFinder);
      expect(triggerRect.bottom <= 844 - 300, isTrue);

      await tester.enterText(triggerInputFinder, 'Caffeine');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      expect(find.text('Caffeine'), findsOneWidget);
    },
  );
}
