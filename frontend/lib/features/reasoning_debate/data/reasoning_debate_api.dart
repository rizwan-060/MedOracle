import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../models/reasoning_debate_models.dart';

class ReasoningDebateApi {
  ReasoningDebateApi(this._api, this._httpClient);

  final MedOracleApiClient _api;
  final http.Client _httpClient;

  Future<List<ReasoningSessionSummary>> getHistory() async {
    final raw = await _api.getJson('/api/v1/analysis/history');
    if (raw is! List) {
      throw const FormatException('Analysis history response must be a list.');
    }
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ReasoningSessionSummary.fromJson)
        .where((entry) => entry.sessionId.isNotEmpty)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> getReasoningGraph(String sessionId) async {
    final raw = await _api.getJson(
      '/api/v1/analysis/${Uri.encodeComponent(sessionId)}/reasoning-graph',
    );
    return _requireMap(raw, 'Reasoning graph');
  }

  Future<Map<String, dynamic>?> getConsensus(String sessionId) async {
    final raw = await _api.getJson(
      '/api/v1/consensus/${Uri.encodeComponent(sessionId)}/result',
    );
    return _requireMap(raw, 'Consensus result');
  }

  Future<Map<String, dynamic>?> getTranscript(String sessionId) async {
    final raw = await _api.getJson(
      '/api/v1/consensus/${Uri.encodeComponent(sessionId)}/transcript',
    );
    return _requireMap(raw, 'Debate transcript');
  }

  Future<Map<String, dynamic>> exportGraph({
    required String sessionId,
    required List<ReasoningDebateEvent> events,
  }) async {
    final rawAnalysis = await _api.getJson(
      '/api/v1/analysis/${Uri.encodeComponent(sessionId)}/result',
    );
    final analysis = _requireMap(rawAnalysis, 'Analysis result');
    final rawOutputs = analysis['agent_outputs'];
    final agentOutputs = rawOutputs is List
        ? rawOutputs
              .whereType<Map<String, dynamic>>()
              .take(20)
              .map(_safeAgentOutput)
              .toList(growable: false)
        : const <Map<String, dynamic>>[];
    final rawVerdict = analysis['consensus_verdict'];
    final verdict = rawVerdict is Map<String, dynamic>
        ? <String, dynamic>{
            if (rawVerdict['primary_diagnoses'] is List)
              'primary_diagnoses': rawVerdict['primary_diagnoses'],
            if (rawVerdict['primary_condition'] is String)
              'primary_condition': rawVerdict['primary_condition'],
            if (rawVerdict['resolution_summary'] is String)
              'resolution_summary': rawVerdict['resolution_summary'],
            if (rawVerdict['consensus_confidence'] is num)
              'consensus_confidence': rawVerdict['consensus_confidence'],
          }
        : null;
    final result = await _api.postJson(
      '/api/v1/analysis/explainability/export',
      body: <String, dynamic>{
        'session_id': sessionId,
        'agent_outputs': agentOutputs,
        'consensus_resolution': ?verdict,
        'debate_event_refs': events
            .take(500)
            .map(
              (event) => <String, dynamic>{
                'sequence_number': event.sequenceNumber,
                'event_type': event.eventType,
              },
            )
            .toList(growable: false),
      },
    );
    return _requireMap(result, 'Export result');
  }

  Stream<ReasoningDebateEvent> streamEvents(
    String sessionId, {
    int afterSequence = 0,
  }) async* {
    final request = http.Request(
      'GET',
      _api.buildUri(
        '/api/v1/consensus/sessions/${Uri.encodeComponent(sessionId)}/stream',
      ),
    )..headers['Accept'] = 'text/event-stream';
    final accessToken = _api.accessToken;
    if (accessToken != null && accessToken.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $accessToken';
    }
    if (afterSequence > 0) {
      request.headers['Last-Event-ID'] = afterSequence.toString();
    }

    late final http.StreamedResponse response;
    try {
      response = await _httpClient
          .send(request)
          .timeout(ApiConfig.defaultTimeout);
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        message: 'Debate stream connection timed out.',
        errorCode: 'TIMEOUT',
      );
    } on http.ClientException catch (error) {
      throw ApiException(
        statusCode: 0,
        message: error.message,
        errorCode: 'NETWORK_ERROR',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = utf8.decode(await response.stream.toBytes());
      throw ApiException(
        statusCode: response.statusCode,
        message: body.isEmpty
            ? 'Debate stream request failed with status ${response.statusCode}.'
            : body,
      );
    }

    String? eventId;
    var eventName = 'message';
    final data = StringBuffer();

    ReasoningDebateEvent? parseEvent() {
      if (data.isEmpty) return null;
      final decoded = jsonDecode(data.toString());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
          'Debate stream event must be a JSON object.',
        );
      }
      return ReasoningDebateEvent.fromSse(
        id: eventId ?? '',
        eventName: eventName,
        json: decoded,
      );
    }

    await for (final line
        in response.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (line.isEmpty) {
        final event = parseEvent();
        if (event != null) yield event;
        eventId = null;
        eventName = 'message';
        data.clear();
      } else if (line.startsWith(':')) {
        continue;
      } else if (line.startsWith('id:')) {
        eventId = line.substring(3).trim();
      } else if (line.startsWith('event:')) {
        eventName = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        if (data.isNotEmpty) data.write('\n');
        data.write(line.substring(5).trimLeft());
      }
    }
    final finalEvent = parseEvent();
    if (finalEvent != null) yield finalEvent;
  }

  static Map<String, dynamic> _safeAgentOutput(Map<String, dynamic> output) {
    final findings = output['findings']?.toString().trim();
    final evidence = output['evidence'];
    return <String, dynamic>{
      if (output['agent_role'] is String) 'agent_role': output['agent_role'],
      if (findings != null && findings.isNotEmpty)
        'findings': findings.length > 280
            ? findings.substring(0, 280)
            : findings,
      if (output['confidence'] is num) 'confidence': output['confidence'],
      if (evidence is List)
        'evidence': evidence.take(20).map((item) => item.toString()).toList(),
    };
  }

  static Map<String, dynamic> _requireMap(dynamic value, String label) {
    if (value is! Map<String, dynamic>) {
      throw FormatException('$label response must be an object.');
    }
    return value;
  }
}

final reasoningDebateApiProvider = Provider<ReasoningDebateApi>((ref) {
  return ReasoningDebateApi(
    ref.watch(medOracleApiClientProvider),
    ref.watch(httpClientProvider),
  );
});
