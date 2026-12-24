import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/widgets/module_state_views.dart';
import '../data/trajectory_history_api.dart';
import '../models/trajectory_history_models.dart';

class TrajectoryHistoryState {
  const TrajectoryHistoryState({
    this.forecasts = const <TrajectoryForecast>[],
    this.forecastAId,
    this.forecastBId,
    this.observationForecastId,
    this.comparison,
    this.observation,
    this.detailForecastId,
    this.forecastDetails,
    this.isLoading = false,
    this.isLoadingDetails = false,
    this.isComparing = false,
    this.isSavingObservation = false,
    this.error,
    this.detailsError,
    this.comparisonError,
    this.observationError,
  });

  final List<TrajectoryForecast> forecasts;
  final String? forecastAId;
  final String? forecastBId;
  final String? observationForecastId;
  final TrajectoryComparison? comparison;
  final TrajectoryObservation? observation;
  final String? detailForecastId;
  final TrajectoryForecast? forecastDetails;
  final bool isLoading;
  final bool isLoadingDetails;
  final bool isComparing;
  final bool isSavingObservation;
  final String? error;
  final String? detailsError;
  final String? comparisonError;
  final String? observationError;

  TrajectoryHistoryState copyWith({
    List<TrajectoryForecast>? forecasts,
    String? forecastAId,
    String? forecastBId,
    String? observationForecastId,
    TrajectoryComparison? comparison,
    bool clearComparison = false,
    TrajectoryObservation? observation,
    bool clearObservation = false,
    String? detailForecastId,
    TrajectoryForecast? forecastDetails,
    bool clearForecastDetails = false,
    bool? isLoading,
    bool? isLoadingDetails,
    bool? isComparing,
    bool? isSavingObservation,
    String? error,
    bool clearError = false,
    String? detailsError,
    bool clearDetailsError = false,
    String? comparisonError,
    bool clearComparisonError = false,
    String? observationError,
    bool clearObservationError = false,
  }) {
    return TrajectoryHistoryState(
      forecasts: forecasts ?? this.forecasts,
      forecastAId: forecastAId ?? this.forecastAId,
      forecastBId: forecastBId ?? this.forecastBId,
      observationForecastId:
          observationForecastId ?? this.observationForecastId,
      comparison: clearComparison ? null : (comparison ?? this.comparison),
      observation: clearObservation ? null : (observation ?? this.observation),
      detailForecastId: detailForecastId ?? this.detailForecastId,
      forecastDetails: clearForecastDetails
          ? null
          : (forecastDetails ?? this.forecastDetails),
      isLoading: isLoading ?? this.isLoading,
      isLoadingDetails: isLoadingDetails ?? this.isLoadingDetails,
      isComparing: isComparing ?? this.isComparing,
      isSavingObservation: isSavingObservation ?? this.isSavingObservation,
      error: clearError ? null : (error ?? this.error),
      detailsError: clearDetailsError
          ? null
          : (detailsError ?? this.detailsError),
      comparisonError: clearComparisonError
          ? null
          : (comparisonError ?? this.comparisonError),
      observationError: clearObservationError
          ? null
          : (observationError ?? this.observationError),
    );
  }
}

class TrajectoryHistoryNotifier extends Notifier<TrajectoryHistoryState> {
  int _requestGeneration = 0;
  int _detailsGeneration = 0;

  @override
  TrajectoryHistoryState build() {
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      final loggedOut =
          previous?.isAuthenticated == true && !next.isAuthenticated;
      final switchedUser =
          previous?.user?.id != null &&
          next.user?.id != null &&
          previous!.user!.id != next.user!.id;
      if (loggedOut || switchedUser) {
        _requestGeneration++;
        _detailsGeneration++;
        state = const TrajectoryHistoryState();
      }
    });
    return const TrajectoryHistoryState();
  }

  Future<void> loadHistory() async {
    if (!ref.read(authControllerProvider).isAuthenticated || state.isLoading) {
      return;
    }
    final generation = ++_requestGeneration;
    final userId = ref.read(authControllerProvider).user?.id;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final forecasts = await ref
          .read(trajectoryHistoryApiProvider)
          .getHistory();
      if (!_isCurrentRequest(generation, userId)) return;
      final forecastAId = forecasts.isEmpty ? null : forecasts.first.forecastId;
      final forecastBId = forecasts.length < 2 ? null : forecasts[1].forecastId;
      state = TrajectoryHistoryState(
        forecasts: forecasts,
        forecastAId: forecastAId,
        forecastBId: forecastBId,
        observationForecastId: forecastAId,
      );
    } catch (error) {
      if (!_isCurrentRequest(generation, userId)) return;
      state = state.copyWith(isLoading: false, error: formatApiError(error));
    }
  }

  Future<void> loadForecastDetails(String forecastId) async {
    if (!ref.read(authControllerProvider).isAuthenticated ||
        forecastId.isEmpty) {
      return;
    }
    final generation = ++_detailsGeneration;
    final userId = ref.read(authControllerProvider).user?.id;
    state = state.copyWith(
      detailForecastId: forecastId,
      clearForecastDetails: true,
      isLoadingDetails: true,
      clearDetailsError: true,
    );
    try {
      final details = await ref
          .read(trajectoryHistoryApiProvider)
          .getForecast(forecastId);
      if (generation != _detailsGeneration ||
          !ref.read(authControllerProvider).isAuthenticated ||
          ref.read(authControllerProvider).user?.id != userId) {
        return;
      }
      state = state.copyWith(isLoadingDetails: false, forecastDetails: details);
    } catch (error) {
      if (generation != _detailsGeneration ||
          !ref.read(authControllerProvider).isAuthenticated ||
          ref.read(authControllerProvider).user?.id != userId) {
        return;
      }
      state = state.copyWith(
        isLoadingDetails: false,
        detailsError: formatApiError(error),
      );
    }
  }

  void selectForecastA(String? forecastId) {
    state = state.copyWith(
      forecastAId: forecastId,
      clearComparison: true,
      clearComparisonError: true,
    );
  }

  void selectForecastB(String? forecastId) {
    state = state.copyWith(
      forecastBId: forecastId,
      clearComparison: true,
      clearComparisonError: true,
    );
  }

  void selectObservationForecast(String? forecastId) {
    state = state.copyWith(
      observationForecastId: forecastId,
      clearObservation: true,
      clearObservationError: true,
    );
  }

  Future<bool> compareSelected() async {
    final idA = state.forecastAId;
    final idB = state.forecastBId;
    if (!ref.read(authControllerProvider).isAuthenticated) return false;
    if (idA == null || idB == null || idA == idB) {
      state = state.copyWith(
        comparisonError: 'Choose two different forecasts to compare.',
      );
      return false;
    }
    if (state.isComparing) return false;

    final generation = _requestGeneration;
    final userId = ref.read(authControllerProvider).user?.id;
    state = state.copyWith(
      isComparing: true,
      clearComparison: true,
      clearComparisonError: true,
    );
    try {
      final comparison = await ref
          .read(trajectoryHistoryApiProvider)
          .compare(forecastIdA: idA, forecastIdB: idB);
      if (!_isCurrentRequest(generation, userId)) return false;
      state = state.copyWith(isComparing: false, comparison: comparison);
      return true;
    } catch (error) {
      if (!_isCurrentRequest(generation, userId)) return false;
      state = state.copyWith(
        isComparing: false,
        comparisonError: formatApiError(error),
      );
      return false;
    }
  }

  Future<bool> addObservation({
    required double? observedRiskPercent,
    required int? actualOutcomeLabel,
    required String? notes,
  }) async {
    final forecastId = state.observationForecastId;
    if (!ref.read(authControllerProvider).isAuthenticated) return false;
    if (forecastId == null) {
      state = state.copyWith(
        observationError: 'Select a forecast before adding an observation.',
      );
      return false;
    }
    if (observedRiskPercent == null && actualOutcomeLabel == null) {
      state = state.copyWith(
        observationError:
            'Enter an observed risk or select an outcome before saving.',
      );
      return false;
    }
    if (observedRiskPercent != null &&
        (observedRiskPercent < 0 || observedRiskPercent > 100)) {
      state = state.copyWith(
        observationError: 'Observed risk must be between 0 and 100 percent.',
      );
      return false;
    }
    if (actualOutcomeLabel != null &&
        actualOutcomeLabel != 0 &&
        actualOutcomeLabel != 1) {
      state = state.copyWith(
        observationError: 'Outcome must be either 0 or 1.',
      );
      return false;
    }
    if (state.isSavingObservation) return false;

    final generation = _requestGeneration;
    final userId = ref.read(authControllerProvider).user?.id;
    final normalizedNotes = notes?.trim();
    final safeNotes = normalizedNotes == null || normalizedNotes.isEmpty
        ? null
        : normalizedNotes.length > 2000
        ? normalizedNotes.substring(0, 2000)
        : normalizedNotes;
    final payload = <String, dynamic>{
      'observed_risk_percent': ?observedRiskPercent,
      'actual_outcome_label': ?actualOutcomeLabel,
      'notes': ?safeNotes,
    };
    state = state.copyWith(
      isSavingObservation: true,
      clearObservationError: true,
    );
    try {
      final observation = await ref
          .read(trajectoryHistoryApiProvider)
          .addObservation(forecastId: forecastId, payload: payload);
      if (!_isCurrentRequest(generation, userId) ||
          state.observationForecastId != forecastId) {
        return false;
      }
      state = state.copyWith(
        isSavingObservation: false,
        observation: observation,
      );
      return true;
    } catch (error) {
      if (!_isCurrentRequest(generation, userId) ||
          state.observationForecastId != forecastId) {
        return false;
      }
      state = state.copyWith(
        isSavingObservation: false,
        observationError: formatApiError(error),
      );
      return false;
    }
  }

  bool _isCurrentRequest(int generation, String? userId) {
    return generation == _requestGeneration &&
        ref.read(authControllerProvider).isAuthenticated &&
        ref.read(authControllerProvider).user?.id == userId;
  }
}

final trajectoryHistoryProvider =
    NotifierProvider<TrajectoryHistoryNotifier, TrajectoryHistoryState>(
      TrajectoryHistoryNotifier.new,
    );
