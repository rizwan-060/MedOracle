import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/network/api_client.dart';
import 'package:medoracle/features/trajectory_history/providers/trajectory_history_provider.dart';
import 'package:medoracle/features/trajectory_history/screens/trajectory_history_screen.dart';

Future<void> _signIn(ProviderContainer container) async {
  await container
      .read(authControllerProvider.notifier)
      .login(email: 'patient@example.test', password: 'FakePassword123!');
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

Map<String, dynamic> _forecast(String id) => <String, dynamic>{
  'forecast_id': id,
  'overall_direction': 'improving',
  'current_risk_percent': 24.5,
  'generated_at': '2026-01-01T00:00:00Z',
  'horizons': <Map<String, dynamic>>[
    <String, dynamic>{
      'horizon_days': 365,
      'horizon_label': '12 months',
      'projected_risk_percent': 19.0,
      'direction': 'improving',
      'status_label': 'projected',
    },
  ],
  'limitations': <String>[],
  'decision_support_disclaimer': 'Mock-only decision support.',
};

void main() {
  group('Trajectory history module', () {
    test(
      'loads forecasts, compares two, and records a mock observation',
      () async {
        final called = <String>[];
        final mock = MockClient((request) async {
          called.add('${request.method} ${request.url.path}');
          if (request.url.path == '/api/v1/auth/login') {
            return _json({
              'access_token': 'test-token',
              'refresh_token': 'refresh',
            });
          }
          if (request.url.path == '/api/v1/auth/me') {
            return _json({
              'id': 'user-1',
              'email': 'patient@example.test',
              'full_name': 'Fake Patient',
              'is_active': true,
              'is_verified': true,
            });
          }
          if (request.url.path == '/api/v1/patient/profile') return _json({});
          if (request.url.path == '/api/v1/trajectory/history') {
            return _json([_forecast('forecast-a'), _forecast('forecast-b')]);
          }
          if (request.url.path == '/api/v1/trajectory/forecast-a') {
            return _json(_forecast('forecast-a'));
          }
          if (request.url.path ==
              '/api/v1/trajectory/compare/forecast-a/forecast-b') {
            return _json({
              'summary': 'Mock comparison.',
              'direction_shift': 'stable -> improving',
              'horizon_deltas': [
                {'horizon_days': 365, 'delta_risk_percent': -2.0},
              ],
            });
          }
          if (request.url.path ==
              '/api/v1/trajectory/forecast-a/observations') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['observed_risk_percent'], 31.0);
            expect(body['actual_outcome_label'], 0);
            expect(body['notes'], 'Mock observation');
            return _json({
              'id': 'observation-1',
              'forecast_id': 'forecast-a',
              'user_id': 'user-1',
              'observed_at': '2026-02-01T00:00:00Z',
              'actual_outcome_label': 0,
              'observed_risk_percent': 31.0,
              'notes': 'Mock observation',
              'created_at': '2026-02-01T00:00:00Z',
            }, 201);
          }
          return _json({'detail': 'not found'}, 404);
        });

        final container = ProviderContainer(
          overrides: [httpClientProvider.overrideWithValue(mock)],
        );
        addTearDown(container.dispose);
        await _signIn(container);

        final notifier = container.read(trajectoryHistoryProvider.notifier);
        await notifier.loadHistory();
        expect(
          container.read(trajectoryHistoryProvider).forecasts,
          hasLength(2),
        );
        await notifier.loadForecastDetails('forecast-a');
        expect(
          container.read(trajectoryHistoryProvider).forecastDetails?.forecastId,
          'forecast-a',
        );
        expect(await notifier.compareSelected(), isTrue);
        expect(
          container.read(trajectoryHistoryProvider).comparison?.summary,
          'Mock comparison.',
        );
        expect(
          await notifier.addObservation(
            observedRiskPercent: 31,
            actualOutcomeLabel: 0,
            notes: 'Mock observation',
          ),
          isTrue,
        );
        expect(
          container.read(trajectoryHistoryProvider).observation?.id,
          'observation-1',
        );
        expect(
          called,
          contains('POST /api/v1/trajectory/forecast-a/observations'),
        );
      },
    );

    testWidgets(
      'handles empty history, signed-out access, and request errors',
      (tester) async {
        var protectedCalls = 0;
        final signedOutClient = MockClient((request) async {
          protectedCalls++;
          return _json({});
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [httpClientProvider.overrideWithValue(signedOutClient)],
            child: const MaterialApp(home: TrajectoryHistoryScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Sign in required'), findsOneWidget);
        expect(protectedCalls, 0);

        var failHistory = false;
        final mock = MockClient((request) async {
          if (request.url.path == '/api/v1/auth/login') {
            return _json({
              'access_token': 'test-token',
              'refresh_token': 'refresh',
            });
          }
          if (request.url.path == '/api/v1/auth/me') {
            return _json({
              'id': 'user-1',
              'email': 'patient@example.test',
              'full_name': 'Fake Patient',
              'is_active': true,
              'is_verified': true,
            });
          }
          if (request.url.path == '/api/v1/patient/profile') return _json({});
          if (request.url.path == '/api/v1/trajectory/history') {
            return failHistory
                ? _json({'detail': 'mock history failure'}, 500)
                : _json([]);
          }
          return _json({'detail': 'mock failure'}, 500);
        });
        final container = ProviderContainer(
          overrides: [httpClientProvider.overrideWithValue(mock)],
        );
        addTearDown(container.dispose);
        await _signIn(container);
        final notifier = container.read(trajectoryHistoryProvider.notifier);
        await notifier.loadHistory();
        expect(container.read(trajectoryHistoryProvider).forecasts, isEmpty);
        failHistory = true;
        await notifier.loadHistory();
        expect(container.read(trajectoryHistoryProvider).error, isNotNull);
        expect(
          await notifier.addObservation(
            observedRiskPercent: null,
            actualOutcomeLabel: null,
            notes: null,
          ),
          isFalse,
        );
        expect(
          container.read(trajectoryHistoryProvider).observationError,
          contains('Select a forecast'),
        );
      },
    );
  });
}
