import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../models/patient_profile_model.dart';

/// API client wrapper for `/api/v1/patient/profile`.
class PatientProfileApi {
  PatientProfileApi(this._client);

  final MedOracleApiClient _client;

  static const String _profilePath = '/api/v1/patient/profile';

  Future<PatientProfile> getProfile() async {
    final raw = await _client.getJson(_profilePath);
    if (raw is Map<String, dynamic>) {
      return PatientProfile.fromJson(raw);
    }
    return const PatientProfile();
  }

  Future<PatientProfile> updateProfile(Map<String, dynamic> payload) async {
    final raw = await _client.putJson(_profilePath, body: payload);
    if (raw is Map<String, dynamic>) {
      return PatientProfile.fromJson(raw);
    }
    throw const ApiException(
      statusCode: 500,
      message: 'Unexpected response format from server.',
    );
  }
}

final patientProfileApiProvider = Provider<PatientProfileApi>((ref) {
  return PatientProfileApi(ref.watch(medOracleApiClientProvider));
});
