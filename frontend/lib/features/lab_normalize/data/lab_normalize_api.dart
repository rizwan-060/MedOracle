import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../models/lab_normalize_models.dart';

class LabNormalizeApi {
  LabNormalizeApi(this._client);

  final MedOracleApiClient _client;

  Future<BiomarkerNormalizeResult> normalize({
    required List<Map<String, dynamic>> extractedItems,
    String? labName,
    String? reportDate,
  }) async {
    final raw = await _client.postJson(
      '/api/v1/laboratory/biomarkers/normalize',
      body: <String, dynamic>{
        if (labName != null && labName.trim().isNotEmpty)
          'lab_name': labName.trim(),
        if (reportDate != null && reportDate.trim().isNotEmpty)
          'report_date': reportDate.trim(),
        'extracted_items': extractedItems,
      },
    );
    return BiomarkerNormalizeResult.fromJson(raw as Map<String, dynamic>);
  }

  Future<void> saveNormalizedLab({
    required String testDate,
    String? labName,
    required Map<String, dynamic> biomarkers,
  }) async {
    await _client.postJson(
      '/api/v1/laboratory/',
      body: <String, dynamic>{
        'test_date': testDate,
        if (labName != null && labName.trim().isNotEmpty)
          'lab_name': labName.trim(),
        'biomarkers': biomarkers,
      },
    );
  }
}

final labNormalizeApiProvider = Provider<LabNormalizeApi>((ref) {
  return LabNormalizeApi(ref.watch(medOracleApiClientProvider));
});
