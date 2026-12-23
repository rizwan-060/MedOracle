import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/network/api_client.dart';
import '../../../data/models/doctor_model.dart';
import '../../intake/providers/as2b_meds_family_provider.dart';
import '../../intake/providers/as3_symptoms_provider.dart';
import '../../intake/providers/as4_labs_vitals_provider.dart';
import '../../intake/providers/as5_review_provider.dart';
import '../../intake/providers/clinical_status_provider.dart';

/// Live backend assessment, consensus, trajectory, and doctor recommendation state.
class AssessmentSessionState {
  const AssessmentSessionState({
    this.isSubmitting = false,
    this.error,
    this.sessionId,
    this.assessment,
    this.analysisBundle,
    this.trajectory,
    this.history = const <Map<String, dynamic>>[],
    this.doctors = const <Doctor>[],
    this.lastSubmittedAt,
  });

  final bool isSubmitting;
  final String? error;
  final String? sessionId;
  final Map<String, dynamic>? assessment;
  final Map<String, dynamic>? analysisBundle;
  final Map<String, dynamic>? trajectory;
  final List<Map<String, dynamic>> history;
  final List<Doctor> doctors;
  final DateTime? lastSubmittedAt;

  bool get hasLiveAssessment => assessment != null || analysisBundle != null;

  double? get cardiovascularRiskPercent {
    final cardio = assessment?['cardiovascular'];
    if (cardio is Map<String, dynamic>) {
      final v = cardio['risk_percentage'];
      if (v is num) return v.toDouble();
    }
    final score = analysisBundle?['consensus_score'];
    if (score is num) return score.toDouble();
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

  String? get clinicalSummary {
    final direct = assessment?['clinical_summary'] as String?;
    if (direct != null && direct.isNotEmpty) return direct;
    final verdict = analysisBundle?['consensus_verdict'];
    if (verdict is Map<String, dynamic>) {
      return (verdict['clinical_summary'] ?? verdict['summary']) as String?;
    }
    return null;
  }

  Map<String, dynamic>? get reasoningGraph =>
      analysisBundle?['reasoning_graph'] as Map<String, dynamic>?;

  AssessmentSessionState copyWith({
    bool? isSubmitting,
    String? error,
    bool clearError = false,
    String? sessionId,
    Map<String, dynamic>? assessment,
    Map<String, dynamic>? analysisBundle,
    Map<String, dynamic>? trajectory,
    List<Map<String, dynamic>>? history,
    List<Doctor>? doctors,
    DateTime? lastSubmittedAt,
  }) {
    return AssessmentSessionState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      error: clearError ? null : (error ?? this.error),
      sessionId: sessionId ?? this.sessionId,
      assessment: assessment ?? this.assessment,
      analysisBundle: analysisBundle ?? this.analysisBundle,
      trajectory: trajectory ?? this.trajectory,
      history: history ?? this.history,
      doctors: doctors ?? this.doctors,
      lastSubmittedAt: lastSubmittedAt ?? this.lastSubmittedAt,
    );
  }
}

class AssessmentSessionController extends Notifier<AssessmentSessionState> {
  @override
  AssessmentSessionState build() {
    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      final loggedOut = (prev?.isAuthenticated == true) && !next.isAuthenticated;
      final switchedUser = prev?.user?.id != null &&
          next.user?.id != null &&
          prev!.user!.id != next.user!.id;
      if (loggedOut || switchedUser) {
        resetSessionAndIntake();
      }
    });
    return const AssessmentSessionState();
  }

  /// Clears session results and intake form drafts so another user starts clean.
  void resetSessionAndIntake() {
    ref.read(clinicalStatusProvider.notifier).reset();
    ref.read(as2bMedsFamilyProvider.notifier).reset();
    ref.read(as3SymptomsProvider.notifier).reset();
    ref.read(as4LabsProvider.notifier).reset();
    ref.read(as5ReviewProvider.notifier).reset();
    state = const AssessmentSessionState();
  }

  MedOracleApiClient get _api => ref.read(medOracleApiClientProvider);

  /// Hydrates the latest persisted AnalysisSession and history after login.
  Future<void> loadLatestAndHistory() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return;

    Map<String, dynamic>? latestBundle;
    List<Map<String, dynamic>> historyList = state.history;
    List<Doctor> matchedDoctors = state.doctors;

    try {
      final latestRes = await _api.getJson('/api/v1/analysis/latest');
      if (latestRes is Map<String, dynamic> &&
          latestRes['status'] == 'completed') {
        latestBundle = latestRes;
        if (latestRes['doctor_recommendations'] is List) {
          matchedDoctors =
              _parseDoctors(latestRes['doctor_recommendations'] as List);
        }
      }
    } catch (_) {
      // 404 when no sessions exist yet is non-fatal.
    }

    try {
      final histRes = await _api.getJson('/api/v1/analysis/history');
      if (histRes is List) {
        historyList = histRes.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {
      // Non-fatal.
    }

    if (latestBundle != null || historyList.isNotEmpty) {
      state = state.copyWith(
        sessionId: latestBundle?['session_id'] as String?,
        analysisBundle: latestBundle ?? state.analysisBundle,
        assessment: (latestBundle?['patient_assessment'] as Map<String, dynamic>?) ??
            state.assessment,
        trajectory: (latestBundle?['disease_trajectory'] as Map<String, dynamic>?) ??
            state.trajectory,
        history: historyList,
        doctors: matchedDoctors,
      );
    }
  }

  /// Persists intake data to the backend when authenticated and runs the
  /// unified `POST /api/v1/analysis/run` pipeline.
  Future<bool> submitFullIntakeAndAssess() async {
    ref.read(as5ReviewProvider.notifier).submit();

    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) {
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

      final runRes = await _api.postJson(
        '/api/v1/analysis/run',
        body: const <String, dynamic>{'include_consensus': true},
      ) as Map<String, dynamic>;

      final assessmentJson =
          runRes['patient_assessment'] as Map<String, dynamic>?;
      final trajectoryJson =
          runRes['disease_trajectory'] as Map<String, dynamic>?;
      List<Doctor> matchedDoctors = state.doctors;
      if (runRes['doctor_recommendations'] is List) {
        matchedDoctors =
            _parseDoctors(runRes['doctor_recommendations'] as List);
      }

      List<Map<String, dynamic>> historyList = state.history;
      try {
        final histRes = await _api.getJson('/api/v1/analysis/history');
        if (histRes is List) {
          historyList = histRes.whereType<Map<String, dynamic>>().toList();
        }
      } catch (_) {
        // Non-fatal: fall back to current list if history endpoint fails.
      }

      state = AssessmentSessionState(
        isSubmitting: false,
        sessionId: runRes['session_id'] as String?,
        analysisBundle: runRes,
        assessment: assessmentJson,
        trajectory: trajectoryJson,
        history: historyList,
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
    final biomarkers = <String, dynamic>{};
    if (labs.vitalsEntered) {
      biomarkers['systolic_bp'] = labs.systolic.toDouble();
      biomarkers['diastolic_bp'] = labs.diastolic.toDouble();
    }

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

    if (biomarkers.isEmpty &&
        labs.labClinic.trim().isEmpty &&
        labs.testDate.trim().isEmpty) {
      return;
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
