import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../models/health_records_models.dart';

/// API client for medical history, symptoms, and laboratory endpoints.
class HealthRecordsApi {
  HealthRecordsApi(this._client);

  final MedOracleApiClient _client;

  Future<MedicalHistoryRecord?> getMedicalHistory() async {
    try {
      final raw = await _client.getJson('/api/v1/medical-history/');
      if (raw is Map<String, dynamic>) {
        return MedicalHistoryRecord.fromJson(raw);
      }
      return null;
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<List<SymptomReportRecord>> listSymptoms({int limit = 50}) async {
    final raw = await _client.getJson(
      '/api/v1/symptoms/',
      queryParameters: <String, String>{'limit': '$limit'},
    );
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(SymptomReportRecord.fromJson)
          .toList();
    }
    return const <SymptomReportRecord>[];
  }

  Future<SymptomReportRecord> getSymptom(String reportId) async {
    final raw = await _client.getJson('/api/v1/symptoms/$reportId');
    return SymptomReportRecord.fromJson(raw as Map<String, dynamic>);
  }

  Future<void> deleteSymptom(String reportId) async {
    await _client.delete('/api/v1/symptoms/$reportId');
  }

  Future<List<LabResultRecord>> listLabs({int limit = 50}) async {
    final raw = await _client.getJson(
      '/api/v1/laboratory/',
      queryParameters: <String, String>{'limit': '$limit'},
    );
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(LabResultRecord.fromJson)
          .toList();
    }
    return const <LabResultRecord>[];
  }

  Future<LabResultRecord> getLab(String labId) async {
    final raw = await _client.getJson('/api/v1/laboratory/$labId');
    return LabResultRecord.fromJson(raw as Map<String, dynamic>);
  }

  Future<void> deleteLab(String labId) async {
    await _client.delete('/api/v1/laboratory/$labId');
  }
}

final healthRecordsApiProvider = Provider<HealthRecordsApi>((ref) {
  return HealthRecordsApi(ref.watch(medOracleApiClientProvider));
});
