import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../models/risk_calculator_models.dart';

class RiskCalculatorsApi {
  RiskCalculatorsApi(this._client);

  final MedOracleApiClient _client;

  Future<RiskCalculatorResult> calculateCardio(
      Map<String, dynamic> body) async {
    final raw = await _client.postJson('/api/v1/risk/cardiovascular', body: body);
    return RiskCalculatorResult.fromCardioJson(raw as Map<String, dynamic>);
  }

  Future<RiskCalculatorResult> calculateDiabetes(
      Map<String, dynamic> body) async {
    final raw = await _client.postJson('/api/v1/risk/diabetes', body: body);
    return RiskCalculatorResult.fromDiabetesJson(raw as Map<String, dynamic>);
  }

  Future<RiskCalculatorResult> calculateKidney(
      Map<String, dynamic> body) async {
    final raw = await _client.postJson('/api/v1/risk/kidney', body: body);
    return RiskCalculatorResult.fromKidneyJson(raw as Map<String, dynamic>);
  }
}

final riskCalculatorsApiProvider = Provider<RiskCalculatorsApi>((ref) {
  return RiskCalculatorsApi(ref.watch(medOracleApiClientProvider));
});
