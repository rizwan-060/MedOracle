import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medoracle/core/routing/route_names.dart';
import 'package:medoracle/features/auth/screens/login_screen.dart';
import 'package:medoracle/features/auth/screens/signup_screen.dart';
import 'package:medoracle/features/onboarding/screens/onboarding_welcome_screen.dart';
import 'package:medoracle/main.dart';

void main() {
  testWidgets('App starts on the onboarding welcome screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: MedOracleApp()));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingWelcomeScreen), findsOneWidget);
  });

  Widget buildAuthTestApp() {
    final GoRouter router = GoRouter(
      initialLocation: RouteNames.login,
      routes: <RouteBase>[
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
      ],
    );
    return ProviderScope(
      child: MaterialApp.router(routerConfig: router),
    );
  }

  testWidgets('Login requires an email and password', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildAuthTestApp());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Log In'));
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();

    expect(find.text('Required'), findsNWidgets(2));
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('Sign Up link opens the sign-up screen and back returns', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildAuthTestApp());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Sign Up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign Up'));
    await tester.pumpAndSettle();

    expect(find.byType(SignUpScreen), findsOneWidget);

    await tester.tap(find.text('Back to login'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
