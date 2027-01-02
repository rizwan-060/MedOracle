import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/network/api_client.dart';
import '../../../data/models/doctor_model.dart';
import '../models/assessment_data.dart';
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
      final p = cardio['probability'];
      if (p is num) return p.toDouble() * 100.0;
    }
    final trajCurr = trajectory?['current_risk_percent'];
    if (trajCurr is num) return trajCurr.toDouble();
    final score = analysisBundle?['consensus_score'];
    if (score is num) return score.toDouble();
    return null;
  }

  double? get diabetesRiskPercent {
    final diab = assessment?['diabetes'];
    if (diab is Map<String, dynamic>) {
      final v = diab['risk_percentage'];
      if (v is num) return v.toDouble();
      final p = diab['probability'];
      if (p is num) return p.toDouble() * 100.0;
    }
    return null;
  }

  String? get clinicalSummary {
    final verdict = analysisBundle?['consensus_verdict'];
    if (verdict is Map<String, dynamic>) {
      final consensusText = verdict['resolution_summary'] ??
          verdict['clinical_summary'] ??
          verdict['summary'];
      if (consensusText is String && consensusText.trim().isNotEmpty) {
        return consensusText.trim();
      }
    }
    final direct = assessment?['clinical_summary'] as String?;
    if (direct != null && direct.trim().isNotEmpty) return direct.trim();
    return null;
  }

  Map<String, dynamic>? get reasoningGraph =>
      analysisBundle?['reasoning_graph'] as Map<String, dynamic>?;

  /// Overall consensus confidence percentage (0–100) from live backend results.
  double? get consensusConfidencePercent {
    final score = analysisBundle?['consensus_score'];
    if (score is num) return score.toDouble();
    final verdict = analysisBundle?['consensus_verdict'];
    if (verdict is Map<String, dynamic>) {
      final vc = verdict['consensus_confidence'] ?? verdict['final_confidence'];
      if (vc is num) return vc.toDouble();
    }
    return cardiovascularRiskPercent;
  }

  /// Primary condition or diagnosis title from live consensus or ML results.
  String? get primaryConditionTitle {
    final verdict = analysisBundle?['consensus_verdict'];
    if (verdict is Map<String, dynamic>) {
      final primaryList = verdict['primary_diagnoses'];
      if (primaryList is List && primaryList.isNotEmpty) {
        final first = primaryList.first.toString().trim();
        if (first.isNotEmpty) return _humanizeIdentifier(first);
      }
      final direct = verdict['primary_condition'] ?? verdict['primary_risk_category'];
      if (direct is String && direct.trim().isNotEmpty) {
        return _humanizeIdentifier(direct);
      }
    }
    if (cardiovascularRiskPercent != null) {
      return 'Cardiovascular Risk Assessment';
    }
    return null;
  }

  /// Human-readable urgency label from backend urgency or risk score.
  String? get urgencyDisplayLabel {
    final rawUrgency = analysisBundle?['urgency_level']?.toString().toLowerCase();
    if (rawUrgency != null && rawUrgency.isNotEmpty) {
      return switch (rawUrgency) {
        'emergency' || 'immediate' => 'Emergency',
        'urgent' || 'high' => 'High Urgency',
        'moderate' => 'Moderate Urgency',
        _ => 'Low Urgency',
      };
    }
    final pct = cardiovascularRiskPercent;
    if (pct == null) return null;
    if (pct >= 20) return 'High Urgency';
    if (pct >= 10) return 'Moderate Urgency';
    return 'Low Urgency';
  }

  /// Recommended specialist label from backend consensus or top matched doctor.
  String? get recommendedSpecialty {
    final spec = analysisBundle?['recommended_specialty'];
    if (spec is String && spec.trim().isNotEmpty) return spec.trim();
    if (doctors.isNotEmpty) return doctors.first.specialty;
    return null;
  }

  /// Top reasoning input facts extracted from the backend reasoning graph.
  List<ReasoningFact> get reasoningFacts {
    final nodes = reasoningGraph?['nodes'];
    if (nodes is List) {
      final facts = <ReasoningFact>[];
      for (final node in nodes.whereType<Map<String, dynamic>>()) {
        final type = (node['type'] ?? '').toString();
        if (type == 'symptom' || type == 'history' || type == 'lab' || type == 'evidence') {
          final label = (node['label'] ?? '').toString().trim();
          if (label.isNotEmpty && !facts.any((f) => f.label == label)) {
            facts.add(ReasoningFact(label: label));
          }
        }
        if (facts.length >= 3) break;
      }
      if (facts.isNotEmpty) return facts;
    }
    return const <ReasoningFact>[];
  }

  /// Specialist model summary chips extracted from persisted `agent_outputs`.
  List<ReasoningModel> get reasoningModels {
    final raw = analysisBundle?['agent_outputs'];
    if (raw is! List || raw.isEmpty) return const <ReasoningModel>[];
    final models = <ReasoningModel>[];
    for (final item in raw.whereType<Map<String, dynamic>>()) {
      final role = (item['agent_role'] ?? '').toString();
      if (role.toLowerCase().contains('explain')) continue;
      final conf = (item['confidence'] as num?)?.round();
      models.add(ReasoningModel(
        name: _shortAgentName(role),
        confidence: conf,
      ));
      if (models.length >= 3) break;
    }
    return models;
  }

  /// Detailed specialist check cards built from live `agent_outputs`.
  List<SpecialistCheck> get specialistChecks {
    final raw = analysisBundle?['agent_outputs'];
    if (raw is! List || raw.isEmpty) return const <SpecialistCheck>[];
    final checks = <SpecialistCheck>[];
    for (final item in raw.whereType<Map<String, dynamic>>()) {
      final role = (item['agent_role'] ?? '').toString();
      if (role.toLowerCase().contains('explain')) continue;
      final conf = (item['confidence'] as num?)?.round();
      final findings = (item['findings'] ?? '').toString().trim();
      final reasoning = (item['reasoning_chain'] is List)
          ? (item['reasoning_chain'] as List)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .take(3)
              .toList()
          : const <String>[];
      final evidenceList = (item['evidence'] is List)
          ? (item['evidence'] as List)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .take(4)
              .toList()
          : const <String>[];
      final facts = <DetailFact>[
        for (final ev in evidenceList) _parseDetailFact(ev),
      ];
      checks.add(SpecialistCheck(
        title: _checkTitle(role),
        badge: conf != null ? '$conf% sure' : 'Reviewed',
        headline: findings.isNotEmpty
            ? findings
            : 'Reviewed your clinical inputs for this domain.',
        tags: reasoning,
        facts: facts,
        grid: facts.length > 2,
      ));
    }
    return checks;
  }

  /// Live debate challenge and resolution summary from `debate_summary`.
  ({String doubtMessage, String ruledOutMessage, List<String> highlights})?
      get debateInsight {
    if (analysisBundle == null) return null;
    final debate = analysisBundle?['debate_summary'];
    String? doubt;
    final highlights = <String>[];

    if (debate is Map<String, dynamic>) {
      final contra = debate['contradiction_result'];
      if (contra is Map<String, dynamic> && contra['contradictions'] is List) {
        final list = contra['contradictions'] as List;
        if (list.isNotEmpty && list.first is Map<String, dynamic>) {
          final first = list.first as Map<String, dynamic>;
          doubt = (first['description'] ??
                  first['challenge_question'] ??
                  first['summary'])
              ?.toString();
        }
      }
      if ((doubt == null || doubt.trim().isEmpty) &&
          debate['debate_transcript'] is Map<String, dynamic>) {
        final tr = debate['debate_transcript'] as Map<String, dynamic>;
        final rounds = tr['rounds'];
        if (rounds is List && rounds.isNotEmpty && rounds.first is Map<String, dynamic>) {
          final r0 = rounds.first as Map<String, dynamic>;
          final challenges = r0['challenges'] ?? r0['entries'];
          if (challenges is List &&
              challenges.isNotEmpty &&
              challenges.first is Map<String, dynamic>) {
            final c0 = challenges.first as Map<String, dynamic>;
            doubt = (c0['challenge_text'] ?? c0['message'] ?? c0['argument'])
                ?.toString();
          }
        }
      }
    }

    final rawOutputs = analysisBundle?['agent_outputs'];
    if (rawOutputs is List) {
      for (final item in rawOutputs.whereType<Map<String, dynamic>>()) {
        if ((doubt == null || doubt.trim().isEmpty) &&
            item['challenges'] is List &&
            (item['challenges'] as List).isNotEmpty) {
          doubt = (item['challenges'] as List).first.toString();
        }
        if (item['evidence'] is List) {
          for (final ev in item['evidence'] as List) {
            final s = ev.toString().trim();
            if (s.isNotEmpty && highlights.length < 3 && !highlights.contains(s)) {
              highlights.add(s);
            }
          }
        }
      }
    }

    final verdictSummary = clinicalSummary ??
        'All specialist checks reviewed your clinical profile and aligned on the final assessment.';
    return (
      doubtMessage: (doubt != null && doubt.trim().isNotEmpty)
          ? doubt.trim()
          : 'No unresolved clinical contradictions were raised across the specialist checks.',
      ruledOutMessage: verdictSummary,
      highlights: highlights,
    );
  }

  /// Current and 1-year projected risk values from `disease_trajectory`.
  ({int? today, int? projected, String levelLabel, String direction})
      get trajectorySummary {
    final current = (trajectory?['current_risk_percent'] as num?)?.toDouble() ??
        cardiovascularRiskPercent;
    double? projected;
    final horizons = trajectory?['horizons'];
    if (horizons is List && horizons.isNotEmpty) {
      final target = horizons.whereType<Map<String, dynamic>>().lastWhere(
            (h) => h['projected_risk_percent'] is num,
            orElse: () => const <String, dynamic>{},
          );
      final p = target['projected_risk_percent'];
      if (p is num) projected = p.toDouble();
    }
    projected ??= current;
    final todayInt = current?.round().clamp(0, 100);
    final projInt = projected?.round().clamp(0, 100);
    final level = todayInt == null
        ? 'Unknown'
        : (todayInt >= 20 ? 'High' : (todayInt >= 10 ? 'Moderate' : 'Low'));
    final direction =
        (trajectory?['overall_direction'] ?? 'stable').toString().toLowerCase();
    return (
      today: todayInt,
      projected: projInt,
      levelLabel: level,
      direction: direction,
    );
  }

  /// Counterfactual lifestyle reduction actions extracted from `analysisBundle`.
  List<RiskReductionAction> get trajectoryActions {
    final raw = analysisBundle?['counterfactuals'];
    if (raw is! List || raw.isEmpty) return const <RiskReductionAction>[];
    final actions = <RiskReductionAction>[];
    for (final scenario in raw.whereType<Map<String, dynamic>>()) {
      final comps = scenario['horizon_comparisons'];
      final evals = scenario['interventions_evaluated'];
      if (comps is! List || comps.isEmpty) continue;
      final comp = comps.whereType<Map<String, dynamic>>().last;
      final base = (comp['baseline_risk_percent'] as num?)?.toDouble();
      final cf = (comp['counterfactual_risk_percent'] as num?)?.toDouble();
      if (base == null || cf == null) continue;
      final title = (evals is List &&
              evals.isNotEmpty &&
              evals.first is Map<String, dynamic>)
          ? _humanizeIdentifier(
              (evals.first as Map<String, dynamic>)['intervention_type']
                  .toString(),
            )
          : 'Lifestyle Change';
      final denom = base > 0 ? base : 100.0;
      final affected = (cf / denom).clamp(0.0, 1.0);
      final improvement = ((base - cf) / denom).clamp(0.0, 1.0);
      actions.add(RiskReductionAction(
        title: title,
        affectedFraction: affected,
        improvementFraction: improvement,
        value: '${cf.round()}',
      ));
    }
    return actions;
  }

  static String _humanizeIdentifier(String raw) {
    final cleaned = raw.replaceAll('_', ' ').trim();
    if (cleaned.isEmpty) return raw;
    return cleaned
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  static String _shortAgentName(String role) {
    final lower = role.toLowerCase();
    if (lower.contains('symptom')) return 'Symptom AI';
    if (lower.contains('history')) return 'History AI';
    if (lower.contains('lab')) return 'Lab AI';
    if (lower.contains('risk')) return 'Risk AI';
    return _humanizeIdentifier(role);
  }

  static String _checkTitle(String role) {
    final lower = role.toLowerCase();
    if (lower.contains('symptom')) return 'Symptom Check';
    if (lower.contains('history')) return 'Family & History Check';
    if (lower.contains('lab')) return 'Lab & Biomarker Check';
    if (lower.contains('risk')) return 'Risk Ensemble Check';
    return _humanizeIdentifier(role);
  }

  static DetailFact _parseDetailFact(String raw) {
    final idx = raw.indexOf(':');
    if (idx > 0 && idx < raw.length - 1) {
      return DetailFact(
        label: raw.substring(0, idx).trim(),
        value: raw.substring(idx + 1).trim(),
      );
    }
    return DetailFact(label: 'Finding', value: raw);
  }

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

  /// Fetches `/api/v1/analysis/{sessionId}/reasoning-graph` if missing in state.
  Future<void> fetchReasoningGraphIfMissing() async {
    final auth = ref.read(authControllerProvider);
    final sid = state.sessionId;
    if (!auth.isAuthenticated || sid == null || state.reasoningGraph != null) {
      return;
    }
    try {
      final graph = await _api.getJson('/api/v1/analysis/$sid/reasoning-graph');
      if (graph is Map<String, dynamic>) {
        final updatedBundle = Map<String, dynamic>.from(
          state.analysisBundle ?? <String, dynamic>{},
        )..['reasoning_graph'] = graph;
        state = state.copyWith(analysisBundle: updatedBundle);
      }
    } catch (_) {
      // Non-fatal: UI falls back to agent_outputs when graph endpoint fails.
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
        timeout: const Duration(seconds: 90),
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
        distanceKm: (item['distance_km'] as num?)?.toDouble(),
        nextAvailable: nextSlot,
        experienceYears: (doc['experience_years'] as num?)?.toInt() ?? 0,
        city: doc['city']?.toString(),
        area: doc['area']?.toString(),
        rating: (doc['rating'] as num?)?.toDouble(),
        reviewsCount: (doc['reviews_count'] as num?)?.toInt(),
        acceptingPatients: doc['is_available'] as bool?,
        phone: doc['phone']?.toString(),
      );
    }).toList();
  }
}

final assessmentSessionProvider =
    NotifierProvider<AssessmentSessionController, AssessmentSessionState>(
  AssessmentSessionController.new,
);
