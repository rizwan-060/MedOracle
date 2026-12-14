import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/network/api_client.dart';
import '../../../data/models/doctor_model.dart';
import '../../intake/providers/as2b_meds_family_provider.dart';
import '../../intake/providers/as3_symptoms_provider.dart';
import '../../intake/providers/as4_labs_vitals_provider.dart';
import '../../intake/providers/as5_review_provider.dart';
import '../../intake/providers/clinical_status_provider.dart';

/// Live backend assessment, trajectory, and doctor recommendation state.
class AssessmentSessionState {
  const AssessmentSessionState({
    this.isSubmitting = false,
    this.error,
    this.assessment,
    this.trajectory,
    this.doctors = const <Doctor>[],
    this.lastSubmittedAt,
  });

  final bool isSubmitting;
  final String? error;
  final Map<String, dynamic>? assessment;
  final Map<String, dynamic>? trajectory;
  final List<Doctor> doctors;
  final DateTime? lastSubmittedAt;

  bool get hasLiveAssessment => assessment != null;

  double? get cardiovascularRiskPercent {
    final cardio = assessment?['cardiovascular'];
    if (cardio is Map<String, dynamic>) {
      final v = cardio['risk_percentage'];
      if (v is num) return v.toDouble();
    }
    return null;
  }

  double? get diabetesRiskPercent {
    final diab = assessment?['diabetes'];
    if (diab is Map<String, dynamic>) {
      final v = diab['risk_percentage'];
      if (v is num) return v.toDouble();
    }
    return null;
  }

  String? get clinicalSummary => assessment?['clinical_summary'] as String?;

  AssessmentSessionState copyWith({
    bool? isSubmitting,
    String? error,
    bool clearError = false,
    Map<String, dynamic>? assessment,
    Map<String, dynamic>? trajectory,
    List<Doctor>? doctors,
    DateTime? lastSubmittedAt,
  }) {
    return AssessmentSessionState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      error: clearError ? null : (error ?? this.error),
      assessment: assessment ?? this.assessment,
      trajectory: trajectory ?? this.trajectory,
      doctors: doctors ?? this.doctors,
      lastSubmittedAt: lastSubmittedAt ?? this.lastSubmittedAt,
    );
  }
}

class AssessmentSessionController extends Notifier<AssessmentSessionState> {
  @override
  AssessmentSessionState build() => const AssessmentSessionState();

  MedOracleApiClient get _api => ref.read(medOracleApiClientProvider);

  /// Persists intake data to the backend when authenticated and runs
  /// `/api/v1/predictions/patient/me`, trajectory forecast, and doctor matching.
  Future<bool> submitFullIntakeAndAssess() async {
    ref.read(as5ReviewProvider.notifier).submit();

    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) {
      // Unauthenticated preview mode keeps existing offline flow functional.
      state = state.copyWith(
        isSubmitting: false,
        clearError: true,
        lastSubmittedAt: DateTime.now(),
      );
      return true;
    }

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      await _persistMedicalHistory();
      await _persistSymptoms();
      await _persistLabs();

      final assessmentJson = await _api.postJson(
        '/api/v1/predictions/patient/me',
      ) as Map<String, dynamic>;

      Map<String, dynamic>? trajectoryJson;
      try {
        final trajRes = await _api.postJson(
          '/api/v1/trajectory/forecast',
          body: <String, dynamic>{
            'disease_domain': 'cardiovascular',
          },
        );
        if (trajRes is Map<String, dynamic>) {
          trajectoryJson = trajRes;
        }
      } catch (_) {
        // Trajectory requires longitudinal history; non-fatal on first visit.
      }

      List<Doctor> matchedDoctors = state.doctors;
      try {
        final docRes = await _api.getJson('/api/v1/doctors/recommendations');
        if (docRes is Map<String, dynamic> &&
            docRes['recommendations'] is List) {
          matchedDoctors = _parseDoctors(docRes['recommendations'] as List);
        }
      } catch (_) {
        // Doctor recommendations require a completed consensus session; non-fatal.
      }

      state = AssessmentSessionState(
        isSubmitting: false,
        assessment: assessmentJson,
        trajectory: trajectoryJson,
        doctors: matchedDoctors,
        lastSubmittedAt: DateTime.now(),
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isSubmitting: false, error: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(isSubmitting: false, error: e.toString());
      return false;
    }
  }

  Future<void> _persistMedicalHistory() async {
    final clinical = ref.read(clinicalStatusProvider);
    final medsFamily = ref.read(as2bMedsFamilyProvider);

    final meds = medsFamily.medications
        .map((m) => <String, dynamic>{'name': m})
        .toList();
    final family = medsFamily.family
        .map((f) => <String, dynamic>{
              'relative': f.split('(').first.trim().toLowerCase(),
              'condition': f,
            })
        .toList();

    await _api.putJson(
      '/api/v1/medical-history/',
      body: <String, dynamic>{
        'chronic_conditions': clinical.conditions,
        'past_surgeries': clinical.surgeries,
        'current_medications': meds,
        'allergies': clinical.allergies,
        'family_history': family,
        if (clinical.notes.trim().isNotEmpty) 'notes': clinical.notes.trim(),
      },
    );
  }

  Future<void> _persistSymptoms() async {
    final sym = ref.read(as3SymptomsProvider);
    final durationDays = switch (sym.durationIndex) {
      0 || 1 || 2 => 1,
      3 => 3,
      4 => 7,
      5 => 30,
      _ => 1,
    };
    final rawText = sym.notes.trim().isNotEmpty
        ? sym.notes.trim()
        : 'Reported symptoms: ${sym.symptoms.isEmpty ? "general checkup" : sym.symptoms.join(", ")}';
    final reportedText = rawText.length < 5 ? rawText.padRight(5, '.') : rawText;

    await _api.postJson(
      '/api/v1/symptoms/',
      body: <String, dynamic>{
        'reported_text': reportedText,
        'duration_days': durationDays,
        'severity_self_rating': sym.severity.clamp(1, 10),
        'body_locations': sym.selectedLocations,
        'triggers': <String>[
          ...sym.selectedTriggers,
          ...sym.customTriggers,
        ],
        'structured_symptoms': sym.symptoms,
      },
    );
  }

  Future<void> _persistLabs() async {
    final labs = ref.read(as4LabsProvider);
    final biomarkers = <String, dynamic>{
      'systolic_bp': labs.systolic.toDouble(),
      'diastolic_bp': labs.diastolic.toDouble(),
    };

    final keyMap = <String, String>{
      'HbA1c': 'hba1c_percent',
      'Total Cholesterol': 'total_cholesterol_mg_dl',
      'HDL Cholesterol': 'hdl_cholesterol_mg_dl',
      'LDL Cholesterol': 'ldl_cholesterol_mg_dl',
      'Serum Creatinine': 'serum_creatinine_mg_dl',
      'Fasting Blood Glucose': 'fasting_blood_glucose_mg_dl',
    };

    for (final field in labs.bloodFields) {
      final apiKey = keyMap[field.label];
      final parsed = double.tryParse(field.value.trim());
      if (apiKey != null && parsed != null) {
        biomarkers[apiKey] = parsed;
      }
    }

    final now = DateTime.now();
    final todayIso =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final parsedDate = DateTime.tryParse(labs.testDate.trim());
    final testDateIso = parsedDate != null
        ? '${parsedDate.year.toString().padLeft(4, '0')}-${parsedDate.month.toString().padLeft(2, '0')}-${parsedDate.day.toString().padLeft(2, '0')}'
        : todayIso;

    await _api.postJson(
      '/api/v1/laboratory/',
      body: <String, dynamic>{
        'test_date': testDateIso,
        if (labs.labClinic.trim().isNotEmpty) 'lab_name': labs.labClinic.trim(),
        'biomarkers': biomarkers,
      },
    );
  }

  List<Doctor> _parseDoctors(List<dynamic> rawList) {
    return rawList.whereType<Map<String, dynamic>>().map((item) {
      final doc = (item['doctor'] is Map<String, dynamic>)
          ? item['doctor'] as Map<String, dynamic>
          : item;
      final days = (doc['available_days'] is List)
          ? (doc['available_days'] as List).map((e) => e.toString()).toList()
          : const <String>[];
      final nextSlot = days.isNotEmpty
          ? '${days.first}, Available'
          : (doc['is_available'] == true ? 'Available Today' : 'By Appointment');
      return Doctor(
        name: (doc['name'] ?? 'Specialist').toString(),
        specialty: (doc['specialty'] ?? 'Internal Medicine').toString(),
        clinic: (doc['hospital_clinic'] ?? doc['area'] ?? 'Clinic').toString(),
        distanceKm: (item['distance_km'] as num?)?.toDouble() ?? 0.0,
        nextAvailable: nextSlot,
        experienceYears: (doc['experience_years'] as num?)?.toInt() ?? 0,
      );
    }).toList();
  }
}

final assessmentSessionProvider =
    NotifierProvider<AssessmentSessionController, AssessmentSessionState>(
  AssessmentSessionController.new,
);
