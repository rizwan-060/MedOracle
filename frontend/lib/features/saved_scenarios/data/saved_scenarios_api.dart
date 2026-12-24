import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../models/saved_scenario_model.dart';

class SavedScenariosApi {
  SavedScenariosApi(this._client);

  final MedOracleApiClient _client;

  Future<List<SavedScenarioModel>> listScenarios({int limit = 20}) async {
    final raw = await _client.getJson(
      '/api/v1/counterfactual/scenarios',
      queryParameters: <String, String>{'limit': '$limit'},
    );
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(SavedScenarioModel.fromJson)
          .toList();
    }
    return const <SavedScenarioModel>[];
  }

  Future<SavedScenarioModel> getScenario(String scenarioId) async {
    final raw =
        await _client.getJson('/api/v1/counterfactual/scenarios/$scenarioId');
    return SavedScenarioModel.fromJson(raw as Map<String, dynamic>);
  }

  Future<void> deleteScenario(String scenarioId) async {
    await _client.delete('/api/v1/counterfactual/scenarios/$scenarioId');
  }
}

final savedScenariosApiProvider = Provider<SavedScenariosApi>((ref) {
  return SavedScenariosApi(ref.watch(medOracleApiClientProvider));
});
