import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medoracle/core/widgets/app_footer.dart';
import 'package:medoracle/core/widgets/app_header.dart';
import 'package:medoracle/core/widgets/pill_button.dart';

void main() {
  testWidgets('AppHeader renders 207px header, progress bars, and autosaved', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    bool backed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppHeader(
            title: 'Clinical status',
            stepsDone: 2,
            stepsTotal: 5,
            autosaved: true,
            onBack: () => backed = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(AppHeader)).height, 207);
    expect(find.text('Clinical status'), findsOneWidget);
    expect(find.text('Autosaved'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    expect(backed, isTrue);
  });

  testWidgets('AppFooter renders 69px bar cleanly on 360px screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    bool backed = false;
    bool nexted = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: AppFooter(
              nextLabel: 'Continue to medications',
              onBack: () => backed = true,
              onNext: () => nexted = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(AppFooter)).height, 69);
    await tester.tap(find.text('Back'));
    await tester.tap(find.text('Continue to medications'));
    expect(backed, isTrue);
    expect(nexted, isTrue);
  });

  testWidgets('PillButton renders 56px stadium button and fires tap', (
    WidgetTester tester,
  ) async {
    bool tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: PillButton(
              label: 'Start my assessment',
              onPressed: () => tapped = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(PillButton)).height, 56);
    await tester.tap(find.text('Start my assessment'));
    expect(tapped, isTrue);
  });
}
