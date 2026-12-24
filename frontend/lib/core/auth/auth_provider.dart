import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/onboarding/providers/onboarding_provider.dart';
import '../network/api_client.dart';

/// Authenticated MedOracle user summary returned by `/api/v1/auth/me`.
class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.isActive,
    required this.isVerified,
  });

  final String id;
  final String email;
  final String fullName;
  final bool isActive;
  final bool isVerified;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: (json['id'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      isActive: json['is_active'] == true,
      isVerified: json['is_verified'] == true,
    );
  }
}

/// Current authentication state held in Riverpod.
class AuthState {
  const AuthState({
    this.user,
    this.patientProfile,
    this.accessToken,
    this.refreshToken,
    this.isLoading = false,
    this.error,
    this.profileSyncError,
  });

  final AuthUser? user;
  final Map<String, dynamic>? patientProfile;
  final String? accessToken;
  final String? refreshToken;
  final bool isLoading;
  final String? error;
  final String? profileSyncError;

  bool get isAuthenticated => accessToken != null && accessToken!.isNotEmpty;

  AuthState copyWith({
    AuthUser? user,
    Map<String, dynamic>? patientProfile,
    bool clearProfile = false,
    String? accessToken,
    String? refreshToken,
    bool? isLoading,
    String? error,
    bool clearError = false,
    String? profileSyncError,
    bool clearProfileSyncError = false,
  }) {
    return AuthState(
      user: user ?? this.user,
      patientProfile:
          clearProfile ? null : (patientProfile ?? this.patientProfile),
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
      profileSyncError: clearProfileSyncError
          ? null
          : (profileSyncError ?? this.profileSyncError),
    );
  }
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    final client = ref.read(medOracleApiClientProvider);
    client.onTokensRefreshed = (access, refresh) {
      state = state.copyWith(accessToken: access, refreshToken: refresh);
    };
    return const AuthState();
  }

  MedOracleApiClient get _api => ref.read(medOracleApiClientProvider);

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final tokenJson = await _api.postJson(
        '/api/v1/auth/login',
        authenticated: false,
        body: <String, dynamic>{
          'email': email.trim(),
          'password': password,
        },
      ) as Map<String, dynamic>;

      final access = tokenJson['access_token'] as String;
      final refresh = tokenJson['refresh_token'] as String;
      _api.setTokens(accessToken: access, refreshToken: refresh);

      final meJson = await _api.getJson('/api/v1/auth/me')
          as Map<String, dynamic>;
      Map<String, dynamic>? profileJson;
      try {
        final rawProfile = await _api.getJson('/api/v1/patient/profile');
        if (rawProfile is Map<String, dynamic>) {
          profileJson = rawProfile;
        }
      } catch (_) {
        // Profile fetch is best-effort so login succeeds even if profile endpoint fails.
      }
      state = AuthState(
        user: AuthUser.fromJson(meJson),
        patientProfile: profileJson,
        accessToken: _api.accessToken ?? access,
        refreshToken: _api.refreshToken ?? refresh,
        isLoading: false,
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, error: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> register({
    required String email,
    required String password,
    String? fullName,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    final trimmedEmail = email.trim();
    final derivedName = (fullName != null && fullName.trim().length >= 2)
        ? fullName.trim()
        : trimmedEmail.split('@').first.padRight(2, '_');

    try {
      await _api.postJson(
        '/api/v1/auth/register',
        authenticated: false,
        body: <String, dynamic>{
          'email': trimmedEmail,
          'full_name': derivedName,
          'password': password,
        },
      );

      final loggedIn = await login(email: trimmedEmail, password: password);
      if (loggedIn) {
        await _syncOnboardingProfileIfAvailable();
      }
      return loggedIn;
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, error: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Retries syncing onboarding profile fields for the signed-in user.
  Future<bool> syncOnboardingProfile() => _syncOnboardingProfileIfAvailable();

  Future<bool> _syncOnboardingProfileIfAvailable() async {
    final ob = ref.read(onboardingProvider);
    final heightCm = ((ob.heightFt * 12) + ob.heightIn) * 2.54;
    final parsedWeight = double.tryParse(ob.weight.trim());
    final weightKg = parsedWeight == null
        ? null
        : (ob.weightUnit == 'lb' ? parsedWeight * 0.45359237 : parsedWeight);
    final parsedWaist = double.tryParse(ob.waist.trim());
    final waistCm = parsedWaist == null ? null : parsedWaist * 2.54;

    String? gender;
    if (ob.sex != null) {
      final lower = ob.sex!.toLowerCase();
      if (lower.contains('female')) {
        gender = 'female';
      } else if (lower.contains('male')) {
        gender = 'male';
      } else {
        gender = 'other';
      }
    }

    String? smokingStatus;
    if (ob.tobacco == 0) smokingStatus = 'never';
    if (ob.tobacco == 1) smokingStatus = 'former';
    if (ob.tobacco != null && ob.tobacco! >= 2) {
      smokingStatus = 'current_smoker';
    }

    String? activityLevel;
    if (ob.activity == 0) activityLevel = 'sedentary';
    if (ob.activity == 1) activityLevel = 'low';
    if (ob.activity == 2) activityLevel = 'moderate';
    if (ob.activity != null && ob.activity! >= 3) activityLevel = 'high';

    String? stressLevel;
    if (ob.stress == 0) stressLevel = 'low';
    if (ob.stress == 1) stressLevel = 'moderate';
    if (ob.stress != null && ob.stress! >= 2) stressLevel = 'high';

    bool? dailyFruitVeg;
    if (ob.produce == 0) dailyFruitVeg = true;
    if (ob.produce != null && ob.produce! >= 1) dailyFruitVeg = false;

    final now = DateTime.now();
    final birthYear = now.year - ob.age;
    final dob = '$birthYear-01-01';

    final payload = <String, dynamic>{
      'date_of_birth': dob,
      'gender': ?gender,
      'height_cm': double.parse(heightCm.toStringAsFixed(1)),
      if (weightKg != null && weightKg >= 2.0)
        'weight_kg': double.parse(weightKg.toStringAsFixed(1)),
      if (waistCm != null && waistCm >= 30.0)
        'waist_circumference_cm': double.parse(waistCm.toStringAsFixed(1)),
      'smoking_status': ?smokingStatus,
      'activity_level': ?activityLevel,
      if (ob.bloodType != null &&
          RegExp(r'^(A|B|AB|O)[+-]$').hasMatch(ob.bloodType!))
        'blood_group': ob.bloodType,
      'sleep_hours': ob.sleep,
      'daily_fruit_veg_intake': ?dailyFruitVeg,
      'stress_level': ?stressLevel,
    };

    try {
      final res = await _api.putJson('/api/v1/patient/profile', body: payload);
      state = state.copyWith(
        patientProfile: res is Map<String, dynamic> ? res : null,
        clearProfileSyncError: true,
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(profileSyncError: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(profileSyncError: e.toString());
      return false;
    }
  }

  void logout() {
    _api.clearTokens();
    ref.read(onboardingProvider.notifier).reset();
    state = const AuthState();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

