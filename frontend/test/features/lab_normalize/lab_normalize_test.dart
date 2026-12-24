import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/network/api_client.dart';
import 'package:medoracle/features/lab_normalize/providers/lab_normalize_provider.dart';
import 'package:medoracle/features/lab_normalize/screens/lab_normalize_screen.dart';

Future<void> _signIn(ProviderContainer c) async {
  await c.read(authControllerProvider.notifier).login(
        email: 'patient@medoracle.ai',
        password: 'Password123!',
      );
}

void main() {
  group('LabNormalize module', () {
    test('parses lab text rows and normalizes then saves', () async {
      final parsed = parseLabLines('Fasting B.S.: 6.1 mmol/L\nHbA1c, 5.8, %');
      expect(parsed.length, 2);

      var saved = false;
      final mockClient = MockClient((req) async {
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
        if (req.url.path == '/api/v1/laboratory/biomarkers/normalize') {
          return http.Response(
            jsonEncode({
              'total_extracted': 1,
              'normalized_count': 1,
              'canonical_biomarkers_dict': {'fasting_blood_glucose_mg_dl': 109.9},
              'records': [
                {
                  'original_label': 'Fasting B.S.',
                  'display_name': 'Fasting Blood Glucose',
                  'original_value_raw': '6.1',
                  'original_unit': 'mmol/L',
                  'normalized_value': 109.9,
                  'canonical_unit': 'mg/dL',
                  'validation_status': 'NORMALIZED',
                }
              ],
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/laboratory/' && req.method == 'POST') {
          saved = true;
          return http.Response(jsonEncode({'id': 'lab-new'}), 201);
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
            .read(labNormalizeProvider.notifier)
            .previewNormalization(rawText: 'Fasting B.S.: 6.1 mmol/L'),
        isTrue,
      );
      expect(saved, isFalse);
      expect(
        await c
            .read(labNormalizeProvider.notifier)
            .confirmAndSave(testDate: '2026-12-24'),
        isTrue,
      );
      expect(saved, isTrue);
    });

    test('rejects empty text input', () async {
      final mockClient = MockClient((req) async {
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
              'full_name': 'Mahnoor',
              'is_active': true,
              'is_verified': true,
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });
      final c = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mockClient)],
      );
      addTearDown(c.dispose);
      await _signIn(c);
      expect(
        await c.read(labNormalizeProvider.notifier).previewNormalization(rawText: '  '),
        isFalse,
      );
      expect(c.read(labNormalizeProvider).error, isNotNull);
    });

    testWidgets('shows sign-in required when signed out', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            httpClientProvider.overrideWithValue(
              MockClient((_) async => fail('Should not call API signed out')),
            ),
          ],
          child: const MaterialApp(home: LabNormalizeScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in required'), findsOneWidget);
    });
  });
}
