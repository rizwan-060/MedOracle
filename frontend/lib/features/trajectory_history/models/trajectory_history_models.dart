class TrajectoryForecast {
  const TrajectoryForecast({
    required this.forecastId,
    required this.direction,
    this.currentRiskPercent,
    this.generatedAt,
    this.disclaimer,
    this.horizons = const <TrajectoryHorizon>[],
    this.limitations = const <String>[],
  });

  final String forecastId;
  final String direction;
  final double? currentRiskPercent;
  final String? generatedAt;
  final String? disclaimer;
  final List<TrajectoryHorizon> horizons;
  final List<String> limitations;

  factory TrajectoryForecast.fromJson(Map<String, dynamic> json) {
    final rawHorizons = json['horizons'];
    final rawLimitations = json['limitations'];
    return TrajectoryForecast(
      forecastId: (json['forecast_id'] ?? '').toString(),
      direction: (json['overall_direction'] ?? 'insufficient_data').toString(),
      currentRiskPercent: (json['current_risk_percent'] as num?)?.toDouble(),
      generatedAt: json['generated_at']?.toString(),
      disclaimer: json['decision_support_disclaimer']?.toString(),
      horizons: rawHorizons is List
          ? rawHorizons
                .whereType<Map<String, dynamic>>()
                .map(TrajectoryHorizon.fromJson)
                .toList(growable: false)
          : const <TrajectoryHorizon>[],
      limitations: rawLimitations is List
          ? rawLimitations
                .map((item) => item.toString())
                .toList(growable: false)
          : const <String>[],
    );
  }
}

class TrajectoryHorizon {
  const TrajectoryHorizon({
    required this.days,
    required this.label,
    this.projectedRiskPercent,
    this.direction,
    this.status,
  });

  final int days;
  final String label;
  final double? projectedRiskPercent;
  final String? direction;
  final String? status;

  factory TrajectoryHorizon.fromJson(Map<String, dynamic> json) {
    return TrajectoryHorizon(
      days: (json['horizon_days'] as num?)?.toInt() ?? 0,
      label: (json['horizon_label'] ?? 'Future horizon').toString(),
      projectedRiskPercent: (json['projected_risk_percent'] as num?)
          ?.toDouble(),
      direction: json['direction']?.toString(),
      status: json['status_label']?.toString(),
    );
  }
}

class TrajectoryComparison {
  const TrajectoryComparison({
    required this.summary,
    required this.directionShift,
    this.horizonDeltas = const <Map<String, dynamic>>[],
  });

  final String summary;
  final String directionShift;
  final List<Map<String, dynamic>> horizonDeltas;

  factory TrajectoryComparison.fromJson(Map<String, dynamic> json) {
    final rawDeltas = json['horizon_deltas'];
    return TrajectoryComparison(
      summary: (json['summary'] ?? 'Comparison summary unavailable.')
          .toString(),
      directionShift: (json['direction_shift'] ?? 'unknown').toString(),
      horizonDeltas: rawDeltas is List
          ? rawDeltas
                .whereType<Map<String, dynamic>>()
                .map(Map<String, dynamic>.from)
                .toList(growable: false)
          : const <Map<String, dynamic>>[],
    );
  }
}

class TrajectoryObservation {
  const TrajectoryObservation({
    required this.id,
    required this.forecastId,
    required this.observedAt,
    this.actualOutcomeLabel,
    this.observedRiskPercent,
    this.notes,
  });

  final String id;
  final String forecastId;
  final String observedAt;
  final int? actualOutcomeLabel;
  final double? observedRiskPercent;
  final String? notes;

  factory TrajectoryObservation.fromJson(Map<String, dynamic> json) {
    return TrajectoryObservation(
      id: (json['id'] ?? '').toString(),
      forecastId: (json['forecast_id'] ?? '').toString(),
      observedAt: (json['observed_at'] ?? '').toString(),
      actualOutcomeLabel: (json['actual_outcome_label'] as num?)?.toInt(),
      observedRiskPercent: (json['observed_risk_percent'] as num?)?.toDouble(),
      notes: json['notes']?.toString(),
    );
  }
}
