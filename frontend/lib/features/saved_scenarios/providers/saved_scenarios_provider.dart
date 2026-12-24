import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/widgets/module_state_views.dart';
import '../data/saved_scenarios_api.dart';
import '../models/saved_scenario_model.dart';

class SavedScenariosState {
  const SavedScenariosState({
    this.scenarios = const <SavedScenarioModel>[],
    this.isLoading = false,
    this.deletingId,
    this.error,
    this.actionError,
    this.loaded = false,
  });

  final List<SavedScenarioModel> scenarios;
  final bool isLoading;
  final String? deletingId;
  final String? error;
  final String? actionError;
  final bool loaded;

  SavedScenariosState copyWith({
    List<SavedScenarioModel>? scenarios,
    bool? isLoading,
    String? deletingId,
    bool clearDeletingId = false,
    String? error,
    bool clearError = false,
    String? actionError,
    bool clearActionError = false,
    bool? loaded,
  }) {
    return SavedScenariosState(
      scenarios: scenarios ?? this.scenarios,
      isLoading: isLoading ?? this.isLoading,
      deletingId: clearDeletingId ? null : (deletingId ?? this.deletingId),
      error: clearError ? null : (error ?? this.error),
      actionError: clearActionError ? null : (actionError ?? this.actionError),
      loaded: loaded ?? this.loaded,
    );
  }
}

class SavedScenariosNotifier extends Notifier<SavedScenariosState> {
  @override
  SavedScenariosState build() {
    final auth = ref.watch(authControllerProvider);
    if (!auth.isAuthenticated) return const SavedScenariosState();
    return const SavedScenariosState();
  }

  Future<void> loadScenarios() async {
    if (!ref.read(authControllerProvider).isAuthenticated) {
      state = const SavedScenariosState();
      return;
    }
    if (state.isLoading) return;
    state = state.copyWith(
      isLoading: true,
      clearError: true,
      clearActionError: true,
    );
    try {
      final list =
          await ref.read(savedScenariosApiProvider).listScenarios(limit: 50);
      state = state.copyWith(
        scenarios: list,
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

  Future<bool> deleteScenario(String scenarioId) async {
    if (state.deletingId != null) return false;
    state = state.copyWith(deletingId: scenarioId, clearActionError: true);
    try {
      await ref.read(savedScenariosApiProvider).deleteScenario(scenarioId);
      state = state.copyWith(
        scenarios:
            state.scenarios.where((s) => s.scenarioId != scenarioId).toList(),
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

final savedScenariosProvider =
    NotifierProvider<SavedScenariosNotifier, SavedScenariosState>(
  SavedScenariosNotifier.new,
);
