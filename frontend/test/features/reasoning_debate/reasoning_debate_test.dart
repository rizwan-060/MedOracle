import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/network/api_client.dart';
import 'package:medoracle/features/reasoning_debate/providers/reasoning_debate_provider.dart';
import 'package:medoracle/features/reasoning_debate/screens/reasoning_debate_screen.dart';

Future<void> _signIn(ProviderContainer container) async {
  await container
      .read(authControllerProvider.notifier)
      .login(email: 'patient@example.test', password: 'FakePassword123!');
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

void main() {
  group('Reasoning debate module', () {
    test('loads session graph, contradictions, transcript, stream and export', () async {
      final seen = <String>[];
      final mock = MockClient((request) async {
        seen.add('${request.method} ${request.url.path}');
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
        if (request.url.path == '/api/v1/analysis/history') {
          return _json([
            {
              'session_id': 'session-1',
              'status': 'completed',
              'primary_condition': 'Test finding',
              'created_at': '2026-01-01T00:00:00Z',
            },
          ]);
        }
        if (request.url.path == '/api/v1/analysis/session-1/reasoning-graph') {
          return _json({
            'nodes': [
              {'id': 'n1', 'label': 'Fake lab value', 'type': 'lab'},
            ],
            'edges': [],
          });
        }
        if (request.url.path == '/api/v1/consensus/session-1/result') {
          return _json({
            'audit_transcript': {
              'contradiction_records': [
                {'description': 'Mock contradiction'},
              ],
            },
          });
        }
        if (request.url.path == '/api/v1/consensus/session-1/transcript') {
          return _json({
            'transcript_id': 'transcript-1',
            'contradiction_records': [
              {'description': 'Mock contradiction'},
            ],
            'final_resolution_rationale': 'Mock rationale',
          });
        }
        if (request.url.path == '/api/v1/consensus/sessions/session-1/stream') {
          expect(request.headers['Authorization'], 'Bearer test-token');
          return http.Response(
            'id: 1\n'
            'event: debate_started\n'
            'data: {"sequence_number":1,"event_type":"debate_started",'
            '"session_id":"session-1","payload":{"summary":"Mock debate"}}\n\n',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }
        if (request.url.path == '/api/v1/analysis/session-1/result') {
          return _json({
            'agent_outputs': [
              {
                'agent_role': 'test-specialist',
                'findings': 'Fake finding',
                'confidence': 72,
                'reasoning_chain': ['private chain must not be sent'],
              },
            ],
            'consensus_verdict': {'resolution_summary': 'Fake summary'},
          });
        }
        if (request.url.path == '/api/v1/analysis/explainability/export') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(
            (body['agent_outputs'] as List).first.containsKey(
              'reasoning_chain',
            ),
            isFalse,
          );
          return _json({
            'reasoning_graph': {
              'nodes': [
                {'id': 'n1', 'label': 'Export node', 'type': 'claim'},
              ],
              'edges': [],
            },
          });
        }
        return _json({'detail': 'not found'}, 404);
      });

      final container = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mock)],
      );
      addTearDown(container.dispose);
      await _signIn(container);

      final notifier = container.read(reasoningDebateProvider.notifier);
      await notifier.loadHistory();
      expect(container.read(reasoningDebateProvider).sessions, hasLength(1));

      await notifier.selectSession('session-1');
      expect(
        container.read(reasoningDebateProvider).graph?['nodes'],
        isNotEmpty,
      );
      expect(
        container.read(reasoningDebateProvider).transcript?['transcript_id'],
        'transcript-1',
      );

      await notifier.startStream();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(seen, contains('GET /api/v1/consensus/sessions/session-1/stream'));
      expect(
        container.read(reasoningDebateProvider).events.single.eventType,
        'debate_started',
      );

      await notifier.exportGraph();
      expect(
        container.read(reasoningDebateProvider).exportedGraph?['nodes'],
        isNotEmpty,
      );
    });

    testWidgets(
      'shows an empty state without calling protected APIs when signed out',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var protectedCalls = 0;
        final mock = MockClient((request) async {
          if (request.url.path != '/api/v1/auth/login') protectedCalls++;
          return _json({});
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [httpClientProvider.overrideWithValue(mock)],
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: const MaterialApp(home: ReasoningDebateScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Sign in required'), findsOneWidget);
        expect(protectedCalls, 0);
      },
    );

    test('handles empty analysis history and API errors', () async {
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
        if (request.url.path == '/api/v1/analysis/history') {
          return _json([], 200);
        }
        return _json({'detail': 'mock server unavailable'}, 500);
      });
      final container = ProviderContainer(
        overrides: [httpClientProvider.overrideWithValue(mock)],
      );
      addTearDown(container.dispose);
      await _signIn(container);

      final notifier = container.read(reasoningDebateProvider.notifier);
      await notifier.loadHistory();
      expect(container.read(reasoningDebateProvider).sessions, isEmpty);

      await notifier.selectSession('session-error');
      expect(container.read(reasoningDebateProvider).error, isNotNull);
    });
  });
}
