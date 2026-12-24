import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/widgets/module_state_views.dart';
import '../data/health_records_api.dart';
import '../models/health_records_models.dart';

class HealthRecordsState {
  const HealthRecordsState({
    this.medicalHistory,
    this.symptoms = const <SymptomReportRecord>[],
    this.labs = const <LabResultRecord>[],
    this.isLoading = false,
    this.deletingId,
    this.error,
    this.actionError,
    this.loaded = false,
  });

  final MedicalHistoryRecord? medicalHistory;
  final List<SymptomReportRecord> symptoms;
  final List<LabResultRecord> labs;
  final bool isLoading;
  final String? deletingId;
  final String? error;
  final String? actionError;
  final bool loaded;

  HealthRecordsState copyWith({
    MedicalHistoryRecord? medicalHistory,
    bool clearHistory = false,
    List<SymptomReportRecord>? symptoms,
    List<LabResultRecord>? labs,
    bool? isLoading,
    String? deletingId,
    bool clearDeletingId = false,
    String? error,
    bool clearError = false,
    String? actionError,
    bool clearActionError = false,
    bool? loaded,
  }) {
    return HealthRecordsState(
      medicalHistory:
          clearHistory ? null : (medicalHistory ?? this.medicalHistory),
      symptoms: symptoms ?? this.symptoms,
      labs: labs ?? this.labs,
      isLoading: isLoading ?? this.isLoading,
      deletingId: clearDeletingId ? null : (deletingId ?? this.deletingId),
      error: clearError ? null : (error ?? this.error),
      actionError: clearActionError ? null : (actionError ?? this.actionError),
      loaded: loaded ?? this.loaded,
    );
  }
}

class HealthRecordsNotifier extends Notifier<HealthRecordsState> {
  @override
  HealthRecordsState build() {
    final auth = ref.watch(authControllerProvider);
    if (!auth.isAuthenticated) {
      return const HealthRecordsState();
    }
    return const HealthRecordsState();
  }

  Future<void> loadAll() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) {
      state = const HealthRecordsState();
      return;
    }
    if (state.isLoading) return;
    state = state.copyWith(
      isLoading: true,
      clearError: true,
      clearActionError: true,
    );
    try {
      final api = ref.read(healthRecordsApiProvider);
      final results = await Future.wait<Object?>(<Future<Object?>>[
        api.getMedicalHistory(),
        api.listSymptoms(),
        api.listLabs(),
      ]);
      state = state.copyWith(
        medicalHistory: results[0] as MedicalHistoryRecord?,
        clearHistory: results[0] == null,
        symptoms: results[1] as List<SymptomReportRecord>,
        labs: results[2] as List<LabResultRecord>,
        isLoading: false,
        loaded: true,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: formatApiError(e),
      );
    }
  }

  Future<bool> deleteSymptom(String reportId) async {
    if (state.deletingId != null) return false;
    state = state.copyWith(deletingId: reportId, clearActionError: true);
    try {
      await ref.read(healthRecordsApiProvider).deleteSymptom(reportId);
      state = state.copyWith(
        symptoms: state.symptoms.where((s) => s.id != reportId).toList(),
        clearDeletingId: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        clearDeletingId: true,
        actionError: formatApiError(e),
      );
      return false;
    }
  }

  Future<bool> deleteLab(String labId) async {
    if (state.deletingId != null) return false;
    state = state.copyWith(deletingId: labId, clearActionError: true);
    try {
      await ref.read(healthRecordsApiProvider).deleteLab(labId);
      state = state.copyWith(
        labs: state.labs.where((l) => l.id != labId).toList(),
        clearDeletingId: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        clearDeletingId: true,
        actionError: formatApiError(e),
      );
      return false;
    }
  }
}

final healthRecordsProvider =
    NotifierProvider<HealthRecordsNotifier, HealthRecordsState>(
  HealthRecordsNotifier.new,
);
