import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../models/developer_tool_action.dart';

class DeveloperToolsApi {
  DeveloperToolsApi(this._client);

  final MedOracleApiClient _client;

  Future<dynamic> execute(
    DeveloperToolAction action, {
    Map<String, dynamic>? body,
  }) {
    if (action.method == 'GET') {
      return _client.getJson(
        action.path,
        queryParameters: action.queryParameters,
      );
    }
    if (action.method == 'POST') {
      return _client.postJson(action.path, body: body);
    }
    throw UnsupportedError(
      'Unsupported developer tool method: ${action.method}',
    );
  }
}

final developerToolsApiProvider = Provider<DeveloperToolsApi>((ref) {
  return DeveloperToolsApi(ref.watch(medOracleApiClientProvider));
});
