/// Models matching backend `BiomarkerNormalizationBatchResponse`.
class NormalizedBiomarkerItem {
  const NormalizedBiomarkerItem({
    required this.originalLabel,
    required this.displayName,
    this.canonicalId,
    this.originalValueRaw = '',
    this.originalUnit,
    this.normalizedValue,
    this.canonicalUnit = '',
    this.validationStatus = 'NORMALIZED',
    this.abnormalityClassification = 'INDETERMINATE',
    this.clinicalCaveats = const <String>[],
  });

  final String originalLabel;
  final String displayName;
  final String? canonicalId;
  final String originalValueRaw;
  final String? originalUnit;
  final double? normalizedValue;
  final String canonicalUnit;
  final String validationStatus;
  final String abnormalityClassification;
  final List<String> clinicalCaveats;

  factory NormalizedBiomarkerItem.fromJson(Map<String, dynamic> json) {
    return NormalizedBiomarkerItem(
      originalLabel: (json['original_label'] ?? '').toString(),
      displayName: (json['display_name'] ?? json['original_label'] ?? '').toString(),
      canonicalId: json['canonical_id']?.toString(),
      originalValueRaw: (json['original_value_raw'] ?? '').toString(),
      originalUnit: json['original_unit']?.toString(),
      normalizedValue: json['normalized_value'] is num
          ? (json['normalized_value'] as num).toDouble()
          : double.tryParse(json['normalized_value']?.toString() ?? ''),
      canonicalUnit: (json['canonical_unit'] ?? '').toString(),
      validationStatus: (json['validation_status'] ?? 'NORMALIZED').toString(),
      abnormalityClassification:
          (json['abnormality_classification'] ?? 'INDETERMINATE').toString(),
      clinicalCaveats: json['clinical_caveats'] is List
          ? (json['clinical_caveats'] as List).map((e) => e.toString()).toList()
          : const <String>[],
    );
  }
}

class BiomarkerNormalizeResult {
  const BiomarkerNormalizeResult({
    this.totalExtracted = 0,
    this.normalizedCount = 0,
    this.needsReviewCount = 0,
    this.unmappedCount = 0,
    this.canonicalBiomarkersDict = const <String, dynamic>{},
    this.records = const <NormalizedBiomarkerItem>[],
  });

  final int totalExtracted;
  final int normalizedCount;
  final int needsReviewCount;
  final int unmappedCount;
  final Map<String, dynamic> canonicalBiomarkersDict;
  final List<NormalizedBiomarkerItem> records;

  factory BiomarkerNormalizeResult.fromJson(Map<String, dynamic> json) {
    final recs = json['records'];
    return BiomarkerNormalizeResult(
      totalExtracted:
          json['total_extracted'] is num ? (json['total_extracted'] as num).toInt() : 0,
      normalizedCount:
          json['normalized_count'] is num ? (json['normalized_count'] as num).toInt() : 0,
      needsReviewCount: json['needs_review_count'] is num
          ? (json['needs_review_count'] as num).toInt()
          : 0,
      unmappedCount:
          json['unmapped_count'] is num ? (json['unmapped_count'] as num).toInt() : 0,
      canonicalBiomarkersDict: json['canonical_biomarkers_dict'] is Map<String, dynamic>
          ? json['canonical_biomarkers_dict'] as Map<String, dynamic>
          : const <String, dynamic>{},
      records: recs is List
          ? recs
              .whereType<Map<String, dynamic>>()
              .map(NormalizedBiomarkerItem.fromJson)
              .toList()
          : const <NormalizedBiomarkerItem>[],
    );
  }
}
