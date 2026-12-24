import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/network/api_client.dart';
import 'package:medoracle/features/saved_scenarios/providers/saved_scenarios_provider.dart';
import 'package:medoracle/features/saved_scenarios/screens/saved_scenarios_screen.dart';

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
  group('SavedScenarios module', () {
    test('lists and deletes scenarios', () async {
      final mockClient = _buildMock((req) async {
        if (req.url.path == '/api/v1/counterfactual/scenarios' &&
            req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'scenario_id': 'sc-1',
                'disease_domain': 'cardiovascular',
                'status': 'completed',
                'baseline_direction': 'stable',
                'counterfactual_direction': 'improving',
                'horizon_comparisons': [
                  {
                    'horizon_days': 30,
                    'horizon_label': '1 Month',
                    'baseline_risk_percent': 25.0,
                    'counterfactual_risk_percent': 22.0,
                    'delta_risk_percent': -3.0,
                  }
                ],
                'interventions_evaluated': [
                  {'intervention_type': 'physical_activity', 'status': 'applied'}
                ],
              }
            ]),
            200,
          );
        }
        if (req.url.path == '/api/v1/counterfactual/scenarios/sc-1' &&
            req.method == 'DELETE') {
          return http.Response('', 204);
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockClient)],
      );
      addTearDown(container.dispose);

      await _signIn(container);
      await container.read(savedScenariosProvider.notifier).loadScenarios();
      expect(container.read(savedScenariosProvider).scenarios.length, 1);

      expect(
        await container
            .read(savedScenariosProvider.notifier)
            .deleteScenario('sc-1'),
        isTrue,
      );
      expect(container.read(savedScenariosProvider).scenarios, isEmpty);
    });

    test('handles empty list and 500 error', () async {
      final mockEmpty = _buildMock((req) async => http.Response('[]', 200));
      final c1 = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockEmpty)],
      );
      addTearDown(c1.dispose);
      await _signIn(c1);
      await c1.read(savedScenariosProvider.notifier).loadScenarios();
      expect(c1.read(savedScenariosProvider).scenarios, isEmpty);
      expect(c1.read(savedScenariosProvider).error, isNull);

      final mockErr = _buildMock(
        (req) async => http.Response(jsonEncode({'detail': 'Boom'}), 500),
      );
      final c2 = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockErr)],
      );
      addTearDown(c2.dispose);
      await _signIn(c2);
      await c2.read(savedScenariosProvider.notifier).loadScenarios();
      expect(c2.read(savedScenariosProvider).error, isNotNull);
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
          child: const MaterialApp(home: SavedScenariosScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in required'), findsOneWidget);
    });
  });
}
