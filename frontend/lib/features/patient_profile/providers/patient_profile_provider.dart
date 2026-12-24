import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/widgets/module_state_views.dart';
import '../data/patient_profile_api.dart';
import '../models/patient_profile_model.dart';

class PatientProfileState {
  const PatientProfileState({
    this.profile,
    this.isLoading = false,
    this.isSaving = false,
    this.error,
    this.saveError,
    this.saveSuccess = false,
  });

  final PatientProfile? profile;
  final bool isLoading;
  final bool isSaving;
  final String? error;
  final String? saveError;
  final bool saveSuccess;

  PatientProfileState copyWith({
    PatientProfile? profile,
    bool? isLoading,
    bool? isSaving,
    String? error,
    bool clearError = false,
    String? saveError,
    bool clearSaveError = false,
    bool? saveSuccess,
  }) {
    return PatientProfileState(
      profile: profile ?? this.profile,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      error: clearError ? null : (error ?? this.error),
      saveError: clearSaveError ? null : (saveError ?? this.saveError),
      saveSuccess: saveSuccess ?? this.saveSuccess,
    );
  }
}

class PatientProfileNotifier extends Notifier<PatientProfileState> {
  @override
  PatientProfileState build() {
    final auth = ref.watch(authControllerProvider);
    if (!auth.isAuthenticated) {
      return const PatientProfileState();
    }
    if (auth.patientProfile != null) {
      return PatientProfileState(
        profile: PatientProfile.fromJson(auth.patientProfile!),
      );
    }
    return const PatientProfileState();
  }

  Future<void> loadProfile() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) {
      state = const PatientProfileState();
      return;
    }
    if (state.isLoading) return;
    state = state.copyWith(isLoading: true, clearError: true, saveSuccess: false);
    try {
      final profile = await ref.read(patientProfileApiProvider).getProfile();
      state = state.copyWith(profile: profile, isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: formatApiError(e),
      );
    }
  }

  Future<bool> saveProfile(Map<String, dynamic> payload) async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) {
      state = state.copyWith(
        saveError: 'Please sign in to save your profile.',
        saveSuccess: false,
      );
      return false;
    }
    if (state.isSaving) return false;
    state = state.copyWith(
      isSaving: true,
      clearSaveError: true,
      saveSuccess: false,
    );
    try {
      final updated =
          await ref.read(patientProfileApiProvider).updateProfile(payload);
      state = state.copyWith(
        profile: updated,
        isSaving: false,
        saveSuccess: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isSaving: false,
        saveError: formatApiError(e),
        saveSuccess: false,
      );
      return false;
    }
  }

  void clearMessages() {
    state = state.copyWith(clearSaveError: true, saveSuccess: false);
  }
}

final patientProfileProvider =
    NotifierProvider<PatientProfileNotifier, PatientProfileState>(
  PatientProfileNotifier.new,
);
