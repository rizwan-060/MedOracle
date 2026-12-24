/// Models matching backend `CounterfactualSimulationResult`.
class HorizonComparisonModel {
  const HorizonComparisonModel({
    required this.horizonDays,
    required this.horizonLabel,
    this.baselineRiskPercent,
    this.counterfactualRiskPercent,
    this.deltaRiskPercent,
  });

  final int horizonDays;
  final String horizonLabel;
  final double? baselineRiskPercent;
  final double? counterfactualRiskPercent;
  final double? deltaRiskPercent;

  static double? _d(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '');

  factory HorizonComparisonModel.fromJson(Map<String, dynamic> json) {
    return HorizonComparisonModel(
      horizonDays: (json['horizon_days'] is num)
          ? (json['horizon_days'] as num).toInt()
          : 0,
      horizonLabel: (json['horizon_label'] ?? '').toString(),
      baselineRiskPercent: _d(json['baseline_risk_percent']),
      counterfactualRiskPercent: _d(json['counterfactual_risk_percent']),
      deltaRiskPercent: _d(json['delta_risk_percent']),
    );
  }
}

class SavedScenarioModel {
  const SavedScenarioModel({
    required this.scenarioId,
    this.diseaseDomain = 'cardiovascular',
    this.status = 'completed',
    this.baselineDirection = '',
    this.counterfactualDirection = '',
    this.createdAt,
    this.disclaimer,
    this.horizonComparisons = const <HorizonComparisonModel>[],
    this.interventionsEvaluated = const <Map<String, dynamic>>[],
    this.assumptions = const <String>[],
    this.limitations = const <String>[],
  });

  final String scenarioId;
  final String diseaseDomain;
  final String status;
  final String baselineDirection;
  final String counterfactualDirection;
  final String? createdAt;
  final String? disclaimer;
  final List<HorizonComparisonModel> horizonComparisons;
  final List<Map<String, dynamic>> interventionsEvaluated;
  final List<String> assumptions;
  final List<String> limitations;

  factory SavedScenarioModel.fromJson(Map<String, dynamic> json) {
    final horizons = json['horizon_comparisons'];
    final interventions = json['interventions_evaluated'];
    return SavedScenarioModel(
      scenarioId: (json['scenario_id'] ?? '').toString(),
      diseaseDomain: (json['disease_domain'] ?? 'cardiovascular').toString(),
      status: (json['status'] ?? 'completed').toString(),
      baselineDirection: (json['baseline_direction'] ?? '').toString(),
      counterfactualDirection:
          (json['counterfactual_direction'] ?? '').toString(),
      createdAt: json['created_at']?.toString(),
      disclaimer: json['disclaimer']?.toString(),
      horizonComparisons: horizons is List
          ? horizons
              .whereType<Map<String, dynamic>>()
              .map(HorizonComparisonModel.fromJson)
              .toList()
          : const <HorizonComparisonModel>[],
      interventionsEvaluated: interventions is List
          ? interventions.whereType<Map<String, dynamic>>().toList()
          : const <Map<String, dynamic>>[],
      assumptions: json['assumptions'] is List
          ? (json['assumptions'] as List).map((e) => e.toString()).toList()
          : const <String>[],
      limitations: json['limitations'] is List
          ? (json['limitations'] as List).map((e) => e.toString()).toList()
          : const <String>[],
    );
  }
}
