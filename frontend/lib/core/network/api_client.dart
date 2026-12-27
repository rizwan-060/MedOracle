import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

/// Exception raised when a MedOracle backend request fails.
class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.message,
    this.errorCode,
  });

  final int statusCode;
  final String message;
  final String? errorCode;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Overridable HTTP client provider for dependency injection and testing.
final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Overridable base URL provider.
final apiBaseUrlProvider = Provider<String>((ref) => ApiConfig.baseUrl);

/// Thin, token-aware JSON client for MedOracle's FastAPI `/api/v1` surface.
class MedOracleApiClient {
  MedOracleApiClient({
    required this._client,
    required this.baseUrl,
  });

  final http.Client _client;
  final String baseUrl;

  String? _accessToken;
  String? _refreshToken;
  void Function(String accessToken, String refreshToken)? onTokensRefreshed;

  void setTokens({String? accessToken, String? refreshToken}) {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
  }

  void clearTokens() {
    _accessToken = null;
    _refreshToken = null;
  }

  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;

  Uri buildUri(String path, [Map<String, String>? queryParameters]) {
    final normalizedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$normalizedBase$normalizedPath');
    if (queryParameters == null || queryParameters.isEmpty) {
      return uri;
    }
    return uri.replace(queryParameters: queryParameters);
  }

  Map<String, String> _headers({bool authenticated = true}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (authenticated && _accessToken != null && _accessToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_accessToken';
    }
    return headers;
  }

  Future<dynamic> getJson(
    String path, {
    Map<String, String>? queryParameters,
    bool authenticated = true,
  }) async {
    return _sendWithRefresh(
      () => _client
          .get(
            buildUri(path, queryParameters),
            headers: _headers(authenticated: authenticated),
          )
          .timeout(ApiConfig.defaultTimeout),
      authenticated: authenticated,
    );
  }

  Future<dynamic> postJson(
    String path, {
    Object? body,
    bool authenticated = true,
    Duration? timeout,
  }) async {
    final encoded = body == null ? null : jsonEncode(body);
    return _sendWithRefresh(
      () => _client
          .post(
            buildUri(path),
            headers: _headers(authenticated: authenticated),
            body: encoded,
          )
          .timeout(timeout ?? ApiConfig.defaultTimeout),
      authenticated: authenticated,
    );
  }

  Future<dynamic> putJson(
    String path, {
    Object? body,
    bool authenticated = true,
  }) async {
    final encoded = body == null ? null : jsonEncode(body);
    return _sendWithRefresh(
      () => _client
          .put(
            buildUri(path),
            headers: _headers(authenticated: authenticated),
            body: encoded,
          )
          .timeout(ApiConfig.defaultTimeout),
      authenticated: authenticated,
    );
  }

  Future<void> delete(
    String path, {
    bool authenticated = true,
  }) async {
    await _sendWithRefresh(
      () => _client
          .delete(
            buildUri(path),
            headers: _headers(authenticated: authenticated),
          )
          .timeout(ApiConfig.defaultTimeout),
      authenticated: authenticated,
    );
  }

  Future<dynamic> _sendWithRefresh(
    Future<http.Response> Function() requestFn, {
    required bool authenticated,
  }) async {
    http.Response response;
    try {
      response = await requestFn();
    } catch (e) {
      throw ApiException(
        statusCode: 0,
        message: 'Network error connecting to MedOracle backend: $e',
        errorCode: 'NETWORK_ERROR',
      );
    }

    if (response.statusCode == 401 &&
        authenticated &&
        _refreshToken != null &&
        _refreshToken!.isNotEmpty) {
      final refreshed = await _tryRefreshToken();
      if (refreshed) {
        try {
          response = await requestFn();
        } catch (e) {
          throw ApiException(
            statusCode: 0,
            message: 'Network error after token refresh: $e',
            errorCode: 'NETWORK_ERROR',
          );
        }
      }
    }

    return _parseResponse(response);
  }

  Future<bool> _tryRefreshToken() async {
    try {
      final res = await _client
          .post(
            buildUri('/api/v1/auth/refresh'),
            headers: _headers(authenticated: false),
            body: jsonEncode(<String, String>{
              'refresh_token': _refreshToken!,
            }),
          )
          .timeout(ApiConfig.defaultTimeout);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final newAccess = data['access_token'] as String?;
        final newRefresh = data['refresh_token'] as String?;
        if (newAccess != null && newRefresh != null) {
          _accessToken = newAccess;
          _refreshToken = newRefresh;
          onTokensRefreshed?.call(newAccess, newRefresh);
          return true;
        }
      }
    } catch (_) {
      // Fall through to returning false so caller receives the 401.
    }
    return false;
  }

  dynamic _parseResponse(http.Response response) {
    if (response.statusCode == 204 || response.body.trim().isEmpty) {
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return null;
      }
      throw ApiException(
        statusCode: response.statusCode,
        message: 'Request failed with status ${response.statusCode}',
      );
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.body;
      }
      throw ApiException(
        statusCode: response.statusCode,
        message: response.body,
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    String message = 'Request failed with status ${response.statusCode}';
    String? errorCode;
    if (decoded is Map<String, dynamic>) {
      final detail = decoded['detail'];
      if (detail is String && detail.isNotEmpty) {
        message = detail;
      } else if (detail is List && detail.isNotEmpty) {
        message = detail.map((e) => e.toString()).join('; ');
      }
      errorCode = decoded['error_code'] as String?;
    }

    throw ApiException(
      statusCode: response.statusCode,
      message: message,
      errorCode: errorCode,
    );
  }
}

final medOracleApiClientProvider = Provider<MedOracleApiClient>((ref) {
  return MedOracleApiClient(
    client: ref.watch(httpClientProvider),
    baseUrl: ref.watch(apiBaseUrlProvider),
  );
});

