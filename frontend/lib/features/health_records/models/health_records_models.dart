/// Data models for medical history, symptom reports, and lab results.
class MedicalHistoryRecord {
  const MedicalHistoryRecord({
    this.id,
    this.userId,
    this.chronicConditions = const <String>[],
    this.pastSurgeries = const <String>[],
    this.currentMedications = const <Map<String, dynamic>>[],
    this.allergies = const <String>[],
    this.familyHistory = const <Map<String, dynamic>>[],
    this.notes,
    this.createdAt,
    this.updatedAt,
  });

  final String? id;
  final String? userId;
  final List<String> chronicConditions;
  final List<String> pastSurgeries;
  final List<Map<String, dynamic>> currentMedications;
  final List<String> allergies;
  final List<Map<String, dynamic>> familyHistory;
  final String? notes;
  final String? createdAt;
  final String? updatedAt;

  static List<String> _toStringList(dynamic v) {
    if (v is List) return v.map((e) => e.toString()).toList();
    return const <String>[];
  }

  static List<Map<String, dynamic>> _toMapList(dynamic v) {
    if (v is List) {
      return v.whereType<Map<String, dynamic>>().toList();
    }
    return const <Map<String, dynamic>>[];
  }

  factory MedicalHistoryRecord.fromJson(Map<String, dynamic> json) {
    return MedicalHistoryRecord(
      id: json['id']?.toString(),
      userId: json['user_id']?.toString(),
      chronicConditions: _toStringList(json['chronic_conditions']),
      pastSurgeries: _toStringList(json['past_surgeries']),
      currentMedications: _toMapList(json['current_medications']),
      allergies: _toStringList(json['allergies']),
      familyHistory: _toMapList(json['family_history']),
      notes: json['notes']?.toString(),
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
    );
  }

  bool get isEmpty =>
      chronicConditions.isEmpty &&
      pastSurgeries.isEmpty &&
      currentMedications.isEmpty &&
      allergies.isEmpty &&
      familyHistory.isEmpty &&
      (notes == null || notes!.trim().isEmpty);
}

class SymptomReportRecord {
  const SymptomReportRecord({
    required this.id,
    required this.reportedText,
    this.userId,
    this.durationDays,
    this.severitySelfRating,
    this.bodyLocations = const <String>[],
    this.triggers = const <String>[],
    this.structuredSymptoms = const <String>[],
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String? userId;
  final String reportedText;
  final int? durationDays;
  final int? severitySelfRating;
  final List<String> bodyLocations;
  final List<String> triggers;
  final List<String> structuredSymptoms;
  final String? createdAt;
  final String? updatedAt;

  static List<String> _toStringList(dynamic v) {
    if (v is List) return v.map((e) => e.toString()).toList();
    return const <String>[];
  }

  factory SymptomReportRecord.fromJson(Map<String, dynamic> json) {
    return SymptomReportRecord(
      id: (json['id'] ?? '').toString(),
      userId: json['user_id']?.toString(),
      reportedText: (json['reported_text'] ?? '').toString(),
      durationDays: json['duration_days'] is num
          ? (json['duration_days'] as num).toInt()
          : int.tryParse(json['duration_days']?.toString() ?? ''),
      severitySelfRating: json['severity_self_rating'] is num
          ? (json['severity_self_rating'] as num).toInt()
          : int.tryParse(json['severity_self_rating']?.toString() ?? ''),
      bodyLocations: _toStringList(json['body_locations']),
      triggers: _toStringList(json['triggers']),
      structuredSymptoms: _toStringList(json['structured_symptoms']),
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
    );
  }
}

class LabResultRecord {
  const LabResultRecord({
    required this.id,
    required this.testDate,
    this.userId,
    this.labName,
    this.biomarkers = const <String, dynamic>{},
    this.notes,
    this.documentType = 'manual_entry',
    this.isVerified = false,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String? userId;
  final String testDate;
  final String? labName;
  final Map<String, dynamic> biomarkers;
  final String? notes;
  final String documentType;
  final bool isVerified;
  final String? createdAt;
  final String? updatedAt;

  factory LabResultRecord.fromJson(Map<String, dynamic> json) {
    return LabResultRecord(
      id: (json['id'] ?? '').toString(),
      userId: json['user_id']?.toString(),
      testDate: (json['test_date'] ?? '').toString(),
      labName: json['lab_name']?.toString(),
      biomarkers: json['biomarkers'] is Map<String, dynamic>
          ? json['biomarkers'] as Map<String, dynamic>
          : const <String, dynamic>{},
      notes: json['notes']?.toString(),
      documentType: (json['document_type'] ?? 'manual_entry').toString(),
      isVerified: json['is_verified'] == true,
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
    );
  }
}
