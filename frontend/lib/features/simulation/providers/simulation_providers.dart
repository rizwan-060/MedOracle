import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/network/api_client.dart';
import '../../assessment/providers/assessment_session_provider.dart';
import '../models/simulation_models.dart';

/// The lifestyle changes currently being simulated.
///
/// The defaults come straight from the design reference (5 kg, 10 mmHg, no
/// smoking, no daily walk) so the screen opens on the documented scenario.
final lifestyleInputsProvider =
    NotifierProvider<LifestyleInputsController, LifestyleInputs>(
      LifestyleInputsController.new,
    );

/// Controller of [lifestyleInputsProvider].
class LifestyleInputsController extends Notifier<LifestyleInputs> {
  @override
  LifestyleInputs build() => const LifestyleInputs();

  List<String> _syncKey(List<String> order, String key, bool enabled) {
    final next = order.where((k) => k != key).toList();
    if (enabled) next.add(key);
    return next;
  }

  /// Sets the weight reduction, clamped to the slider range.
  void setWeightKg(int value) {
    final clamped = value.clamp(0, LifestyleInputs.maxWeightKg);
    state = state.copyWith(
      weightKg: clamped,
      selectedOrder: _syncKey(state.selectedOrder, 'w', clamped > 0),
    );
  }

  /// Sets the blood pressure reduction, clamped to the slider range.
  void setBloodPressureMmHg(int value) {
    final clamped = value.clamp(0, LifestyleInputs.maxBloodPressureMmHg);
    state = state.copyWith(
      bloodPressureMmHg: clamped,
      selectedOrder: _syncKey(state.selectedOrder, 'b', clamped > 0),
    );
  }

  /// Sets the "quit smoking" switch.
  void setQuitSmoking(bool value) {
    state = state.copyWith(
      quitSmoking: value,
      selectedOrder: _syncKey(state.selectedOrder, 'q', value),
    );
  }

  /// Sets the "walk 30 mins daily" switch.
  void setWalkThirtyMinutesDaily(bool value) {
    state = state.copyWith(
      walkThirtyMinutesDaily: value,
      selectedOrder: _syncKey(state.selectedOrder, 'k', value),
    );
  }

  /// Sets the "eat healthier" switch.
  void setEatHealthier(bool value) {
    state = state.copyWith(
      eatHealthier: value,
      selectedOrder: _syncKey(state.selectedOrder, 'e', value),
    );
  }

  /// Toggles an RS2 habit key (`q`, `b`, `w`, `k`, `e`).
  void toggleHabit(String key) {
    switch (key) {
      case 'q':
        setQuitSmoking(!state.quitSmoking);
      case 'b':
        setBloodPressureMmHg(
          state.isLowerBpSelected ? 0 : LifestyleInputs.maxBloodPressureMmHg,
        );
      case 'w':
        setWeightKg(
          state.isLoseWeightSelected ? 0 : LifestyleInputs.maxWeightKg,
        );
      case 'k':
        setWalkThirtyMinutesDaily(!state.walkThirtyMinutesDaily);
      case 'e':
        setEatHealthier(!state.eatHealthier);
    }
  }

  /// Resets all habits to unselected.
  void reset() {
    state = const LifestyleInputs();
  }
}

/// The live baseline risk percentage used to anchor projections.
final simulationBaselineProvider = Provider<int>((Ref ref) {
  final session = ref.watch(assessmentSessionProvider);
  if (session.hasLiveAssessment) {
    final live = session.trajectorySummary.projected ??
        session.trajectorySummary.today ??
        session.cardiovascularRiskPercent?.round();
    if (live != null) {
      return live.clamp(1, 100);
    }
  }
  return RiskProjection.baselineRisk;
});

/// The risk projection of the current [lifestyleInputsProvider] value.
/// Uses backend counterfactual result when available, otherwise responsive
/// client-side projection anchored to [simulationBaselineProvider].
final riskProjectionProvider = Provider<RiskProjection>((Ref ref) {
  final inputs = ref.watch(lifestyleInputsProvider);
  final baseline = ref.watch(simulationBaselineProvider);
  final backendSim = ref.watch(counterfactualSimulationProvider);
  if (backendSim.simulatedPercent != null && backendSim.baselinePercent != null) {
    final base = backendSim.baselinePercent!.round().clamp(0, 100);
    final sim = backendSim.simulatedPercent!.round().clamp(0, 100);
    return RiskProjection(
      baseline: base,
      simulated: sim,
      delta: (base - sim).clamp(0, 100),
    );
  }
  return RiskProjection.from(inputs, baseline: baseline);
});

class CounterfactualSimulationState {
  const CounterfactualSimulationState({
    this.isLoading = false,
    this.baselinePercent,
    this.simulatedPercent,
    this.scenarioId,
    this.error,
  });

  final bool isLoading;
  final double? baselinePercent;
  final double? simulatedPercent;
  final String? scenarioId;
  final String? error;
}

class CounterfactualSimulationController
    extends Notifier<CounterfactualSimulationState> {
  @override
  CounterfactualSimulationState build() => const CounterfactualSimulationState();

  Future<void> simulateWithBackend() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return;

    final inputs = ref.read(lifestyleInputsProvider);
    final session = ref.read(assessmentSessionProvider);
    final baseline = session.cardiovascularRiskPercent ?? 29.0;

    final interventions = <Map<String, dynamic>>[];
    if (inputs.walkThirtyMinutesDaily) {
      interventions.add(<String, dynamic>{
        'intervention_type': 'physical_activity',
        'parameters': <String, dynamic>{'daily_minutes': 30},
      });
    }
    if (inputs.quitSmoking) {
      interventions.add(<String, dynamic>{
        'intervention_type': 'smoking_cessation',
        'parameters': <String, dynamic>{'quit': true},
      });
    }
    if (inputs.weightKg > 0 ||
        inputs.bloodPressureMmHg > 0 ||
        inputs.eatHealthier) {
      interventions.add(<String, dynamic>{
        'intervention_type': 'dietary_modification',
        'parameters': <String, dynamic>{
          if (inputs.weightKg > 0) 'target_weight_loss_kg': inputs.weightKg,
          if (inputs.bloodPressureMmHg > 0)
            'target_sbp_reduction_mmhg': inputs.bloodPressureMmHg,
          if (inputs.eatHealthier) 'healthy_diet': true,
        },
      });
    }
    if (interventions.isEmpty) {
      state = const CounterfactualSimulationState();
      return;
    }

    state = const CounterfactualSimulationState(isLoading: true);
    try {
      final api = ref.read(medOracleApiClientProvider);
      final res = await api.postJson(
        '/api/v1/counterfactual/simulate',
        body: <String, dynamic>{
          'disease_domain': 'cardiovascular',
          'current_risk_percent': baseline,
          'horizons_days': const <int>[30, 180, 365],
          'interventions': interventions,
        },
      ) as Map<String, dynamic>;

      double? sim365;
      double? base365 = baseline;
      final comparisons = res['horizon_comparisons'];
      if (comparisons is List && comparisons.isNotEmpty) {
        final last = comparisons.last;
        if (last is Map<String, dynamic>) {
          sim365 = (last['counterfactual_risk_percent'] as num?)?.toDouble();
          base365 =
              (last['baseline_risk_percent'] as num?)?.toDouble() ?? baseline;
        }
      }

      state = CounterfactualSimulationState(
        isLoading: false,
        baselinePercent: base365,
        simulatedPercent: sim365,
        scenarioId: res['scenario_id'] as String?,
      );
    } on ApiException catch (e) {
      state = CounterfactualSimulationState(isLoading: false, error: e.message);
    } catch (e) {
      state = CounterfactualSimulationState(
        isLoading: false,
        error: e.toString(),
      );
    }
  }
}

final counterfactualSimulationProvider = NotifierProvider<
    CounterfactualSimulationController, CounterfactualSimulationState>(
  CounterfactualSimulationController.new,
);

/// The action plan the user last saved.
///
/// The dashboard consumes the plan once to confirm the save, then clears it.
final savedActionPlanProvider =
    NotifierProvider<SavedActionPlanController, SavedActionPlan?>(
      SavedActionPlanController.new,
    );

/// Controller of [savedActionPlanProvider].
class SavedActionPlanController extends Notifier<SavedActionPlan?> {
  @override
  SavedActionPlan? build() => null;

  /// Stores [plan] as the user's committed action plan.
  void save(SavedActionPlan plan) => state = plan;

  /// Returns the pending plan and clears it so it is only surfaced once.
  SavedActionPlan? take() {
    final SavedActionPlan? plan = state;
    state = null;
    return plan;
  }
}
