import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../models/trajectory_history_models.dart';

class TrajectoryHistoryApi {
  TrajectoryHistoryApi(this._client);

  final MedOracleApiClient _client;

  Future<List<TrajectoryForecast>> getHistory() async {
    final raw = await _client.getJson('/api/v1/trajectory/history');
    if (raw is! List) {
      throw const FormatException(
        'Trajectory history response must be a list.',
      );
    }
    return raw
        .whereType<Map<String, dynamic>>()
        .map(TrajectoryForecast.fromJson)
        .where((forecast) => forecast.forecastId.isNotEmpty)
        .toList(growable: false);
  }

  Future<TrajectoryForecast> getForecast(String forecastId) async {
    final raw = await _client.getJson(
      '/api/v1/trajectory/${Uri.encodeComponent(forecastId)}',
    );
    if (raw is! Map<String, dynamic>) {
      throw const FormatException(
        'Trajectory forecast response must be an object.',
      );
    }
    return TrajectoryForecast.fromJson(raw);
  }

  Future<TrajectoryComparison> compare({
    required String forecastIdA,
    required String forecastIdB,
  }) async {
    final raw = await _client.getJson(
      '/api/v1/trajectory/compare/${Uri.encodeComponent(forecastIdA)}/${Uri.encodeComponent(forecastIdB)}',
    );
    if (raw is! Map<String, dynamic>) {
      throw const FormatException(
        'Trajectory comparison response must be an object.',
      );
    }
    return TrajectoryComparison.fromJson(raw);
  }

  Future<TrajectoryObservation> addObservation({
    required String forecastId,
    required Map<String, dynamic> payload,
  }) async {
    final raw = await _client.postJson(
      '/api/v1/trajectory/${Uri.encodeComponent(forecastId)}/observations',
      body: payload,
    );
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Observation response must be an object.');
    }
    return TrajectoryObservation.fromJson(raw);
  }
}

final trajectoryHistoryApiProvider = Provider<TrajectoryHistoryApi>((ref) {
  return TrajectoryHistoryApi(ref.watch(medOracleApiClientProvider));
});
