import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:medoracle/core/theme/app_theme.dart';
import 'package:medoracle/features/dashboard/models/dashboard_models.dart';
import 'package:medoracle/features/dashboard/providers/dashboard_providers.dart';
import 'package:medoracle/features/dashboard/screens/home_dashboard_screen.dart';
import 'package:medoracle/features/dashboard/widgets/dashboard_bottom_nav.dart';
import 'package:medoracle/features/dashboard/widgets/dashboard_metric_cards.dart';
import 'package:medoracle/features/dashboard/widgets/dashboard_recent_activity.dart';
import 'package:medoracle/features/dashboard/widgets/dashboard_risk_gauge.dart';

/// Renders the Home Dashboard at the design reference's 390px canvas and
/// writes a PNG to `build/verification/home_dashboard.png` so the screen can
/// be compared side by side with the `v8 - Home - Health Dashboard` frame of
/// `design_refs/MedOracle v3.1 - Intake Flow.html`.
///
/// Run with:  flutter test test/dashboard_render_test.dart
void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('renders the dashboard and captures a PNG', (
    WidgetTester tester,
  ) async {
    final Uint8List fallbackFontBytes =
        File('assets/fonts/PlusJakartaSans.ttf').readAsBytesSync();
    final Map<String, List<Map<Object?, Object?>>> manifestData =
        <String, List<Map<Object?, Object?>>>{
      'assets/fonts/PlusJakartaSans.ttf': <Map<Object?, Object?>>[
        <Object?, Object?>{'asset': 'assets/fonts/PlusJakartaSans.ttf'},
      ],
      'assets/fonts/InstrumentSerif-Regular.ttf': <Map<Object?, Object?>>[
        <Object?, Object?>{'asset': 'assets/fonts/InstrumentSerif-Regular.ttf'},
      ],
      'assets/fonts/Newsreader-Bold.ttf': <Map<Object?, Object?>>[
        <Object?, Object?>{'asset': 'assets/fonts/Newsreader-Bold.ttf'},
      ],
      'assets/fonts/Lexend-Regular.ttf': <Map<Object?, Object?>>[
        <Object?, Object?>{'asset': 'assets/fonts/Lexend-Regular.ttf'},
      ],
      'assets/fonts/Lexend-Bold.ttf': <Map<Object?, Object?>>[
        <Object?, Object?>{'asset': 'assets/fonts/Lexend-Bold.ttf'},
      ],
      'assets/fonts/Lexend-ExtraBold.ttf': <Map<Object?, Object?>>[
        <Object?, Object?>{'asset': 'assets/fonts/Lexend-ExtraBold.ttf'},
      ],
    };
    final ByteData? encodedManifest =
        const StandardMessageCodec().encodeMessage(manifestData);

    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (ByteData? message) async {
        if (message == null) return null;
        final String key = Uri.decodeFull(
          utf8.decode(
            message.buffer.asUint8List(
              message.offsetInBytes,
              message.lengthInBytes,
            ),
          ),
        );
        if (key == 'AssetManifest.bin') {
          return encodedManifest;
        }
        if (key.startsWith('assets/fonts/') && key.endsWith('.ttf') &&
            key != 'assets/fonts/PlusJakartaSans.ttf') {
          return ByteData.sublistView(fallbackFontBytes);
        }
        final File assetFile = File(key);
        if (assetFile.existsSync()) {
          return ByteData.sublistView(assetFile.readAsBytesSync());
        }
        final File unitAssetFile = File('build/unit_test_assets/$key');
        if (unitAssetFile.existsSync()) {
          return ByteData.sublistView(unitAssetFile.readAsBytesSync());
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'flutter/assets',
        null,
      );
      rootBundle.clear();
    });
    const Size canvas = Size(390, 1088);
    tester.view.physicalSize = canvas;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Load the bundled typeface so the capture matches the design reference.
    final FontLoader loader = FontLoader('Plus Jakarta Sans')
      ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans.ttf'));
    await loader.load();

    final GlobalKey boundaryKey = GlobalKey();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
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
              DashboardAssessment(
                title: 'General Wellness',
                date: DateTime(2026, 9, 22),
                status: DashboardAssessmentStatus.completed,
              ),
            ],
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: RepaintBoundary(
            key: boundaryKey,
            child: const HomeDashboardScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // ------------------------------------------------------------------
    // Geometry assertions against the design reference.
    // ------------------------------------------------------------------
    // The dashboard canvas is 390 wide, so the content column is 350 wide
    // (390 - 2 * 20 of page padding).
    expect(tester.getSize(find.byKey(boundaryKey)).width, 390);

    // Header bar: 72px content row inset by 8px, so the 44px avatar and
    // bell are vertically centred on y = 44.
    final Rect greeting = tester.getRect(find.text('Hello, Hafsa'));
    expect(greeting.center.dy, closeTo(44, 1));

    // Hero metric card: 6px below the 80px header, inset by 20px.
    final Rect hero = tester.getRect(find.byType(DashboardHeroMetricCard));
    expect(hero.left, 20);
    expect(hero.right, 370);
    expect(hero.top, 80);

    // The eyebrow inside the hero card is centred.
    final Rect eyebrow = tester.getRect(find.text('LATEST RESULT'));
    expect(eyebrow.center.dx, closeTo(195, 1));
    expect(eyebrow.top, 106);

    // The gauge is 280 x 164 and sits 10px below the eyebrow.
    final Rect gauge = tester.getRect(find.byType(DashboardRiskGauge));
    expect(gauge.size, const Size(280, 164));
    expect(gauge.top, 132);

    // Condition name, urgency pill and the report CTA follow the gauge.
    final Rect condition = tester.getRect(find.text('Coronary Artery Disease Risk'));
    expect(condition.top, 302);
    expect(condition.center.dx, closeTo(195, 1));

    final Rect urgency = tester.getRect(find.text('High urgency'));
    expect(urgency.top, greaterThan(condition.bottom));

    final Rect report = tester.getRect(find.text('View Full Report'));
    expect(report.top, greaterThan(urgency.bottom));

    // "Quick actions" sits below the hero card.
    final Rect quickActions = tester.getRect(find.text('Quick actions'));
    expect(quickActions.top, closeTo(hero.bottom + 24, 1));

    // The primary action card spans the 350px column and starts 12px below the header.
    final Rect primary =
        tester.getRect(find.byType(DashboardPrimaryActionCard));
    expect(primary.width, 350);
    expect(primary.height, greaterThanOrEqualTo(80));
    expect(primary.top, closeTo(quickActions.bottom + 12, 1));

    // The two compact cards share the row: (350 - 16) / 2 = 167 wide each.
    final Finder compactFinder = find.byType(DashboardCompactActionCard);
    expect(compactFinder, findsNWidgets(2));
    expect(tester.getSize(compactFinder.at(0)).width, 167);
    expect(tester.getTopLeft(compactFinder.at(0)).dy, closeTo(primary.bottom + 16, 1));
    expect(tester.getTopLeft(compactFinder.at(1)).dx, 203);

    // "Recent assessments" and the list that follows it.
    final Rect recent = tester.getRect(find.text('Recent assessments'));
    expect(recent.top, greaterThan(tester.getRect(compactFinder.at(0)).bottom));

    final Rect list = tester.getRect(find.byType(DashboardRecentActivity));
    expect(list.top, closeTo(recent.bottom + 12, 1));
    expect(list.height, greaterThanOrEqualTo(153));

    // The bottom navigation bar is 8 + 58 + 22 + a 1px top border = 89.
    expect(tester.getSize(find.byType(DashboardBottomNavBar)).height, 89);
    expect(tester.getTopLeft(find.byType(DashboardBottomNavBar)).dy, 999);

    // The primary call to action is the first quick action.
    expect(find.text('Start New Assessment'), findsOneWidget);
    expect(find.text('Recent assessments'), findsOneWidget);

    // ------------------------------------------------------------------
    // PNG capture for visual comparison with the reference frame.
    // ------------------------------------------------------------------
    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary = boundaryKey.currentContext!
          .findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();

      final Directory outDir = Directory('build/verification');
      if (!outDir.existsSync()) {
        outDir.createSync(recursive: true);
      }
      File('build/verification/home_dashboard.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());

      expect(bytes.lengthInBytes, greaterThan(1000));
    });
  });
}
