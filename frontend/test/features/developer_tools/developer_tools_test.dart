import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/network/api_client.dart';
import 'package:medoracle/features/developer_tools/models/developer_tool_action.dart';
import 'package:medoracle/features/developer_tools/providers/developer_tools_provider.dart';
import 'package:medoracle/features/developer_tools/screens/developer_tools_screen.dart';

Future<void> _signIn(ProviderContainer container) async {
  await container
      .read(authControllerProvider.notifier)
      .login(email: 'developer@example.test', password: 'FakePassword123!');
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

void main() {
  group('Developer tools module', () {
    test(
      'executes a mock request and presents readable response data',
      () async {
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
              'email': 'developer@example.test',
              'full_name': 'Fake Developer',
              'is_active': true,
              'is_verified': true,
            });
          }
          if (request.url.path == '/api/v1/patient/profile') return _json({});
          if (request.url.path == '/api/v1/predictions/symptoms') {
            expect(jsonDecode(request.body), {
              'symptoms': ['mock_symptom'],
            });
            return _json({'top_candidates': [], 'detected_symptoms': []});
          }
          if (request.url.path == '/api/v1/nlp/expand-ontology') {
            return _json({'detail': 'mock service error'}, 500);
          }
          return _json({'detail': 'not found'}, 404);
        });
        final container = ProviderContainer(
          overrides: [httpClientProvider.overrideWithValue(mock)],
        );
        addTearDown(container.dispose);
        await _signIn(container);

        final notifier = container.read(developerToolsProvider.notifier);
        expect(
          await notifier.execute(
            DeveloperToolAction.actions.firstWhere(
              (item) => item.id == 'prediction-symptoms',
            ),
            body: {
              'symptoms': ['mock_symptom'],
            },
          ),
          isTrue,
        );
        expect(container.read(developerToolsProvider).hasResponse, isTrue);
        expect(
          await notifier.execute(
            DeveloperToolAction.actions.firstWhere(
              (item) => item.id == 'nlp-expand',
            ),
            body: {
              'phrase': 'mock phrase',
              'canonical_symptom': 'mock_symptom',
            },
          ),
          isFalse,
        );
        expect(container.read(developerToolsProvider).error, isNotNull);
      },
    );

    test('identifies actions that require shared-write confirmation', () {
      final feedback = DeveloperToolAction.actions.firstWhere(
        (item) => item.id == 'prediction-feedback',
      );
      final expand = DeveloperToolAction.actions.firstWhere(
        (item) => item.id == 'nlp-expand',
      );
      final extract = DeveloperToolAction.actions.firstWhere(
        (item) => item.id == 'nlp-extract',
      );

      expect(needsWriteConfirmation(feedback, const {}), isTrue);
      expect(needsWriteConfirmation(expand, const {}), isTrue);
      expect(
        needsWriteConfirmation(extract, const {'narrative': 'mock'}),
        isTrue,
      );
      expect(
        needsWriteConfirmation(extract, const {
          'narrative': 'mock',
          'record_unmapped': false,
        }),
        isFalse,
      );
    });

    testWidgets('requires sign-in and avoids API calls when signed out', (
      tester,
    ) async {
      var protectedCalls = 0;
      final mock = MockClient((request) async {
        protectedCalls++;
        return _json({});
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [httpClientProvider.overrideWithValue(mock)],
          child: const MaterialApp(home: DeveloperToolsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in required'), findsOneWidget);
      expect(protectedCalls, 0);
    });
  });
}
