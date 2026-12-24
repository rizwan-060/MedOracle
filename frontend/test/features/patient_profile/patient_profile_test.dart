import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/network/api_client.dart';
import 'package:medoracle/features/patient_profile/providers/patient_profile_provider.dart';
import 'package:medoracle/features/patient_profile/screens/patient_profile_screen.dart';

Future<void> _signIn(ProviderContainer container) async {
  await container.read(authControllerProvider.notifier).login(
        email: 'patient@medoracle.ai',
        password: 'Password123!',
      );
}

MockClient _buildAuthMock({
  required Future<http.Response> Function(http.Request) onProfile,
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
      return onProfile(req);
    }
    return http.Response('{}', 404);
  });
}

void main() {
  group('PatientProfile module', () {
    test('loads profile and updates it via PUT', () async {
      Map<String, dynamic>? savedBody;
      final mockClient = _buildAuthMock(onProfile: (http.Request req) async {
        if (req.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'p-1',
              'user_id': 'u-1',
              'gender': 'female',
              'height_cm': 162.0,
              'weight_kg': 58.0,
              'blood_group': 'O+',
              'created_at': '2026-01-01T00:00:00Z',
              'updated_at': '2026-01-02T00:00:00Z',
            }),
            200,
          );
        }
        if (req.method == 'PUT') {
          savedBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'p-1',
              'user_id': 'u-1',
              'gender': 'female',
              'height_cm': 162.0,
              'weight_kg': savedBody!['weight_kg'],
              'blood_group': 'O+',
              'created_at': '2026-01-01T00:00:00Z',
              'updated_at': '2026-01-03T00:00:00Z',
            }),
            200,
          );
        }
        return http.Response('{}', 405);
      });

      final container = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockClient)],
      );
      addTearDown(container.dispose);

      await _signIn(container);
      await container.read(patientProfileProvider.notifier).loadProfile();

      final loaded = container.read(patientProfileProvider);
      expect(loaded.error, isNull);
      expect(loaded.profile?.heightCm, 162.0);
      expect(loaded.profile?.bloodGroup, 'O+');

      final ok = await container
          .read(patientProfileProvider.notifier)
          .saveProfile(<String, dynamic>{'weight_kg': 60.5});
      expect(ok, isTrue);
      expect(savedBody?['weight_kg'], 60.5);
      expect(container.read(patientProfileProvider).profile?.weightKg, 60.5);
    });

    test('handles empty profile gracefully', () async {
      final mockClient = _buildAuthMock(onProfile: (http.Request req) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'id': 'p-empty',
            'user_id': 'u-1',
            'created_at': '2026-01-01T00:00:00Z',
            'updated_at': '2026-01-01T00:00:00Z',
          }),
          200,
        );
      });

      final container = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockClient)],
      );
      addTearDown(container.dispose);

      await _signIn(container);
      await container.read(patientProfileProvider.notifier).loadProfile();

      final state = container.read(patientProfileProvider);
      expect(state.error, isNull);
      expect(state.profile?.isEmpty, isTrue);
    });

    test('handles 500 error on load', () async {
      var calls = 0;
      final mockClient = _buildAuthMock(onProfile: (http.Request req) async {
        calls++;
        if (calls == 1) {
          return http.Response('{}', 200);
        }
        return http.Response(
          jsonEncode(<String, dynamic>{'detail': 'Database error'}),
          500,
        );
      });

      final container = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockClient)],
      );
      addTearDown(container.dispose);

      await _signIn(container);
      await container.read(patientProfileProvider.notifier).loadProfile();

      final state = container.read(patientProfileProvider);
      expect(state.error, contains('server encountered an error'));
    });

    testWidgets('shows sign-in required when signed out',
        (WidgetTester tester) async {
      final mockClient = MockClient((http.Request req) async {
        fail('Protected endpoint should not be called when signed out');
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [httpClientProvider.overrideWithValue(mockClient)],
          child: const MaterialApp(
            home: PatientProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign in required'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
    });
  });
}
