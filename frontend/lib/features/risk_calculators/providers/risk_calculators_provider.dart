import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/widgets/module_state_views.dart';
import '../data/risk_calculators_api.dart';
import '../models/risk_calculator_models.dart';

enum RiskCalculatorType { cardiovascular, diabetes, kidney }

class RiskCalculatorsState {
  const RiskCalculatorsState({
    this.isSubmitting = false,
    this.results = const <RiskCalculatorType, RiskCalculatorResult>{},
    this.errors = const <RiskCalculatorType, String>{},
  });

  final bool isSubmitting;
  final Map<RiskCalculatorType, RiskCalculatorResult> results;
  final Map<RiskCalculatorType, String> errors;

  RiskCalculatorsState copyWith({
    bool? isSubmitting,
    Map<RiskCalculatorType, RiskCalculatorResult>? results,
    Map<RiskCalculatorType, String>? errors,
  }) {
    return RiskCalculatorsState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      results: results ?? this.results,
      errors: errors ?? this.errors,
    );
  }
}

class RiskCalculatorsNotifier extends Notifier<RiskCalculatorsState> {
  @override
  RiskCalculatorsState build() {
    ref.watch(authControllerProvider);
    return const RiskCalculatorsState();
  }

  Future<bool> submit(
    RiskCalculatorType type,
    Map<String, dynamic> payload,
  ) async {
    if (!ref.read(authControllerProvider).isAuthenticated) {
      state = state.copyWith(
        errors: <RiskCalculatorType, String>{
          ...state.errors,
          type: 'Please sign in to run risk calculators.',
        },
      );
      return false;
    }
    if (state.isSubmitting) return false;
    final nextErrors = Map<RiskCalculatorType, String>.from(state.errors)
      ..remove(type);
    state = state.copyWith(isSubmitting: true, errors: nextErrors);
    try {
      final api = ref.read(riskCalculatorsApiProvider);
      final result = switch (type) {
        RiskCalculatorType.cardiovascular =>
          await api.calculateCardio(payload),
        RiskCalculatorType.diabetes => await api.calculateDiabetes(payload),
        RiskCalculatorType.kidney => await api.calculateKidney(payload),
      };
      state = state.copyWith(
        isSubmitting: false,
        results: <RiskCalculatorType, RiskCalculatorResult>{
          ...state.results,
          type: result,
        },
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errors: <RiskCalculatorType, String>{
          ...state.errors,
          type: formatApiError(e),
        },
      );
      return false;
    }
  }
}

final riskCalculatorsProvider =
    NotifierProvider<RiskCalculatorsNotifier, RiskCalculatorsState>(
  RiskCalculatorsNotifier.new,
);
