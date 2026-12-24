import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/network/api_client.dart';
import 'package:medoracle/features/risk_calculators/providers/risk_calculators_provider.dart';
import 'package:medoracle/features/risk_calculators/screens/risk_calculators_screen.dart';

Future<void> _signIn(ProviderContainer container) async {
  await container.read(authControllerProvider.notifier).login(
        email: 'patient@medoracle.ai',
        password: 'Password123!',
      );
}

MockClient _buildMock(Future<http.Response> Function(http.Request) onCall) {
  return MockClient((http.Request req) async {
    if (req.url.path == '/api/v1/auth/login') {
      return http.Response(
        jsonEncode({'access_token': 'acc-1', 'refresh_token': 'ref-1'}),
        200,
      );
    }
    if (req.url.path == '/api/v1/auth/me') {
      return http.Response(
        jsonEncode({
          'id': 'u-1',
          'email': 'patient@medoracle.ai',
          'full_name': 'Mahnoor Test',
          'is_active': true,
          'is_verified': true,
        }),
        200,
      );
    }
    if (req.url.path == '/api/v1/patient/profile') {
      return http.Response('{}', 200);
    }
    return onCall(req);
  });
}

void main() {
  group('RiskCalculators module', () {
    test('calculates heart, diabetes, and kidney scores', () async {
      final mockClient = _buildMock((req) async {
        if (req.url.path == '/api/v1/risk/cardiovascular') {
          return http.Response(
            jsonEncode({
              'model': 'Framingham 10-Year CVD',
              'risk_score_percent': 8.5,
              'risk_category': 'low',
              'parameters': {},
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/risk/diabetes') {
          return http.Response(
            jsonEncode({
              'model': 'FINDRISC',
              'total_score': 7,
              'max_score': 26,
              'risk_category': 'slightly_elevated',
              'ten_year_risk_percent_approx': 4.0,
              'points_breakdown': {},
              'parameters': {},
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/risk/kidney') {
          return http.Response(
            jsonEncode({
              'model': 'CKD-EPI 2021',
              'egfr_ml_min_1_73m2': 98.4,
              'kdigo_stage': 'G1',
              'stage_description': 'Normal or high',
              'clinical_severity': 'normal',
              'parameters': {},
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final c = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockClient)],
      );
      addTearDown(c.dispose);
      await _signIn(c);

      expect(
        await c
            .read(riskCalculatorsProvider.notifier)
            .submit(RiskCalculatorType.cardiovascular, {'age': 45}),
        isTrue,
      );
      expect(
        await c
            .read(riskCalculatorsProvider.notifier)
            .submit(RiskCalculatorType.diabetes, {'age': 45}),
        isTrue,
      );
      expect(
        await c
            .read(riskCalculatorsProvider.notifier)
            .submit(RiskCalculatorType.kidney, {'age': 45}),
        isTrue,
      );

      final res = c.read(riskCalculatorsProvider).results;
      expect(res[RiskCalculatorType.cardiovascular]?.headline, contains('8.5%'));
      expect(res[RiskCalculatorType.diabetes]?.headline, contains('7 / 26'));
      expect(res[RiskCalculatorType.kidney]?.headline, contains('G1'));
    });

    test('records 422 validation error', () async {
      final mockClient = _buildMock(
        (req) async => http.Response(
          jsonEncode({'detail': 'age must be >= 20'}),
          422,
        ),
      );
      final c = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockClient)],
      );
      addTearDown(c.dispose);
      await _signIn(c);

      expect(
        await c
            .read(riskCalculatorsProvider.notifier)
            .submit(RiskCalculatorType.cardiovascular, {'age': 10}),
        isFalse,
      );
      expect(
        c.read(riskCalculatorsProvider).errors[RiskCalculatorType.cardiovascular],
        contains('age'),
      );
    });

    testWidgets('shows sign-in required when signed out',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            httpClientProvider.overrideWithValue(
              MockClient((_) async => fail('Should not call API signed out')),
            ),
          ],
          child: const MaterialApp(home: RiskCalculatorsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in required'), findsOneWidget);
    });
  });
}
