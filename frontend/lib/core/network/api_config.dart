/// API base URL configuration for MedOracle Flutter client.
class ApiConfig {
  const ApiConfig._();

  /// Override at build/run time via `--dart-define=API_BASE_URL=http://10.0.2.2:8000`
  /// for Android emulator or a deployed backend URL.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  static String get apiV1Base => '$baseUrl/api/v1';

  static const Duration defaultTimeout = Duration(seconds: 15);
}

