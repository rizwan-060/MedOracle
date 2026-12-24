/// Models matching backend `/api/v1/risk/{cardiovascular,diabetes,kidney}`.
class RiskCalculatorResult {
  const RiskCalculatorResult({
    required this.model,
    required this.headline,
    required this.category,
    this.details = const <MapEntry<String, String>>[],
    this.disclaimer =
        'This is not a diagnosis. MedOracle is a decision-support assistant. Consult a qualified healthcare professional.',
  });

  final String model;
  final String headline;
  final String category;
  final List<MapEntry<String, String>> details;
  final String disclaimer;

  factory RiskCalculatorResult.fromCardioJson(Map<String, dynamic> json) {
    final pct = json['risk_score_percent'];
    final missing = json['missing_or_assumed'];
    return RiskCalculatorResult(
      model: (json['model'] ?? 'Framingham 10-Year CVD').toString(),
      headline: '${pct ?? '—'}% 10-year CVD risk',
      category: (json['risk_category'] ?? 'unknown').toString(),
      details: <MapEntry<String, String>>[
        if (missing is List && missing.isNotEmpty)
          MapEntry('Assumed / missing', missing.join(', ')),
      ],
      disclaimer: (json['disclaimer'] ??
              'This is not a diagnosis. Consult a qualified healthcare professional.')
          .toString(),
    );
  }

  factory RiskCalculatorResult.fromDiabetesJson(Map<String, dynamic> json) {
    final score = json['total_score'];
    final max = json['max_score'] ?? 26;
    final approx = json['ten_year_risk_percent_approx'];
    final missing = json['missing_or_assumed'];
    return RiskCalculatorResult(
      model: (json['model'] ?? 'FINDRISC').toString(),
      headline: 'Score $score / $max (~$approx% 10-year risk)',
      category: (json['risk_category'] ?? 'unknown').toString(),
      details: <MapEntry<String, String>>[
        if (missing is List && missing.isNotEmpty)
          MapEntry('Assumed / missing', missing.join(', ')),
      ],
      disclaimer: (json['disclaimer'] ??
              'This is not a diagnosis. Consult a qualified healthcare professional.')
          .toString(),
    );
  }

  factory RiskCalculatorResult.fromKidneyJson(Map<String, dynamic> json) {
    final egfr = json['egfr_ml_min_1_73m2'];
    final stage = json['kdigo_stage'] ?? '—';
    final desc = json['stage_description'] ?? '';
    return RiskCalculatorResult(
      model: (json['model'] ?? 'CKD-EPI 2021').toString(),
      headline: 'eGFR $egfr mL/min/1.73m² (Stage $stage)',
      category: (json['clinical_severity'] ?? 'unknown').toString(),
      details: <MapEntry<String, String>>[
        if (desc.toString().isNotEmpty)
          MapEntry('Stage description', desc.toString()),
      ],
      disclaimer: (json['disclaimer'] ??
              'This is not a diagnosis. Consult a qualified healthcare professional.')
          .toString(),
    );
  }
}
