import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/network/api_client.dart';
import 'package:medoracle/features/health_records/providers/health_records_provider.dart';
import 'package:medoracle/features/health_records/screens/health_records_screen.dart';

Future<void> _signIn(ProviderContainer container) async {
  await container.read(authControllerProvider.notifier).login(
        email: 'patient@medoracle.ai',
        password: 'Password123!',
      );
}

MockClient _buildMock({
  Future<http.Response> Function(http.Request)? onEndpoint,
}) {
  return MockClient((http.Request req) async {
    if (req.url.path == '/api/v1/auth/login') {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'access_token': 'acc-1',
          'refresh_token': 'ref-1',
          'token_type': 'bearer',
          'expires_in': 1800,
        }),
        200,
      );
    }
    if (req.url.path == '/api/v1/auth/me') {
      return http.Response(
        jsonEncode(<String, dynamic>{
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
    if (onEndpoint != null) return onEndpoint(req);
    return http.Response('{}', 404);
  });
}

void main() {
  group('HealthRecords module', () {
    test('loads history, symptoms, labs and deletes after server confirms',
        () async {
      final mockClient = _buildMock(onEndpoint: (http.Request req) async {
        if (req.url.path == '/api/v1/medical-history/' && req.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'mh-1',
              'chronic_conditions': <String>['hypertension'],
              'allergies': <String>['penicillin'],
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/symptoms/' && req.method == 'GET') {
          return http.Response(
            jsonEncode(<Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'sym-1',
                'reported_text': 'Headache since yesterday',
                'severity_self_rating': 6,
                'duration_days': 2,
              },
            ]),
            200,
          );
        }
        if (req.url.path == '/api/v1/laboratory/' && req.method == 'GET') {
          return http.Response(
            jsonEncode(<Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'lab-1',
                'test_date': '2026-12-01',
                'lab_name': 'City Lab',
                'biomarkers': <String, dynamic>{'hba1c_percent': 5.8},
              },
            ]),
            200,
          );
        }
        if (req.url.path == '/api/v1/symptoms/sym-1' && req.method == 'DELETE') {
          return http.Response('', 204);
        }
        if (req.url.path == '/api/v1/laboratory/lab-1' && req.method == 'DELETE') {
          return http.Response('', 204);
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockClient)],
      );
      addTearDown(container.dispose);

      await _signIn(container);
      await container.read(healthRecordsProvider.notifier).loadAll();

      final s = container.read(healthRecordsProvider);
      expect(s.error, isNull);
      expect(s.medicalHistory?.chronicConditions, contains('hypertension'));
      expect(s.symptoms.length, 1);
      expect(s.labs.length, 1);

      expect(
        await container.read(healthRecordsProvider.notifier).deleteSymptom('sym-1'),
        isTrue,
      );
      expect(container.read(healthRecordsProvider).symptoms, isEmpty);

      expect(
        await container.read(healthRecordsProvider.notifier).deleteLab('lab-1'),
        isTrue,
      );
      expect(container.read(healthRecordsProvider).labs, isEmpty);
    });

    test('handles empty records including 404 history', () async {
      final mockClient = _buildMock(onEndpoint: (http.Request req) async {
        if (req.url.path == '/api/v1/medical-history/') {
          return http.Response(
            jsonEncode(<String, dynamic>{'detail': 'Not found'}),
            404,
          );
        }
        return http.Response('[]', 200);
      });

      final container = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockClient)],
      );
      addTearDown(container.dispose);

      await _signIn(container);
      await container.read(healthRecordsProvider.notifier).loadAll();

      final s = container.read(healthRecordsProvider);
      expect(s.error, isNull);
      expect(s.medicalHistory, isNull);
      expect(s.symptoms, isEmpty);
      expect(s.labs, isEmpty);
    });

    test('keeps item when delete returns error', () async {
      final mockClient = _buildMock(onEndpoint: (http.Request req) async {
        if (req.url.path == '/api/v1/medical-history/') {
          return http.Response('{}', 404);
        }
        if (req.url.path == '/api/v1/symptoms/' && req.method == 'GET') {
          return http.Response(
            jsonEncode(<Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'sym-1',
                'reported_text': 'Dizziness',
              },
            ]),
            200,
          );
        }
        if (req.url.path == '/api/v1/laboratory/') {
          return http.Response('[]', 200);
        }
        if (req.url.path == '/api/v1/symptoms/sym-1' && req.method == 'DELETE') {
          return http.Response(jsonEncode({'detail': 'Error'}), 500);
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockClient)],
      );
      addTearDown(container.dispose);

      await _signIn(container);
      await container.read(healthRecordsProvider.notifier).loadAll();

      final ok = await container
          .read(healthRecordsProvider.notifier)
          .deleteSymptom('sym-1');
      expect(ok, isFalse);
      expect(container.read(healthRecordsProvider).symptoms.length, 1);
      expect(container.read(healthRecordsProvider).actionError, isNotNull);
    });

    testWidgets('shows sign-in required when signed out',
        (WidgetTester tester) async {
      final mockClient = MockClient((http.Request req) async {
        fail('Protected endpoint should not be called when signed out');
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [httpClientProvider.overrideWithValue(mockClient)],
          child: const MaterialApp(home: HealthRecordsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign in required'), findsOneWidget);
    });
  });
}
