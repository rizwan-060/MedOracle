import 'package:flutter_riverpod/flutter_riverpod.dart';

enum As3SymptomMetric { severity, duration }

/// Immutable state for the AS3 symptoms reference screen.
class As3SymptomsState {
  const As3SymptomsState({
    this.symptoms = const <String>[],
    this.selectedLocations = const <String>[],
    this.selectedTriggers = const <String>[],
    this.customTriggers = const <String>[],
    this.metric = As3SymptomMetric.severity,
    this.severity = 4,
    this.durationIndex = 0,
    this.symptomQuery = '',
    this.triggerDraft = '',
    this.triggerInputOpen = false,
    this.notes = '',
    this.notesOpen = false,
  });

  static const List<String> durations = <String>[
    '1 hour',
    '6 hours',
    '1 day',
    '3 days',
    '1 week',
    '1 month',
  ];

  static const List<String> suggestions = <String>[
    'Headache',
    'Fatigue',
    'Fever',
    'Cough',
    'Nausea',
    'Dizziness',
    'Shortness of breath',
    'Body ache',
  ];

  final List<String> symptoms;
  final List<String> selectedLocations;
  final List<String> selectedTriggers;
  final List<String> customTriggers;
  final As3SymptomMetric metric;
  final int severity;
  final int durationIndex;
  final String symptomQuery;
  final String triggerDraft;
  final bool triggerInputOpen;
  final String notes;
  final bool notesOpen;

  String get metricLabel => metric == As3SymptomMetric.severity
      ? '$severity'
      : durations[durationIndex];

  List<String> get matchingSuggestions {
    final String query = symptomQuery.trim().toLowerCase();
    if (query.isEmpty) return const <String>[];
    return suggestions
        .where((String item) => item.toLowerCase().contains(query))
        .take(4)
        .toList();
  }

  As3SymptomsState copyWith({
    List<String>? symptoms,
    List<String>? selectedLocations,
    List<String>? selectedTriggers,
    List<String>? customTriggers,
    As3SymptomMetric? metric,
    int? severity,
    int? durationIndex,
    String? symptomQuery,
    String? triggerDraft,
    bool? triggerInputOpen,
    String? notes,
    bool? notesOpen,
  }) {
    return As3SymptomsState(
      symptoms: symptoms ?? this.symptoms,
      selectedLocations: selectedLocations ?? this.selectedLocations,
      selectedTriggers: selectedTriggers ?? this.selectedTriggers,
      customTriggers: customTriggers ?? this.customTriggers,
      metric: metric ?? this.metric,
      severity: severity ?? this.severity,
      durationIndex: durationIndex ?? this.durationIndex,
      symptomQuery: symptomQuery ?? this.symptomQuery,
      triggerDraft: triggerDraft ?? this.triggerDraft,
      triggerInputOpen: triggerInputOpen ?? this.triggerInputOpen,
      notes: notes ?? this.notes,
      notesOpen: notesOpen ?? this.notesOpen,
    );
  }
}

class As3SymptomsController extends Notifier<As3SymptomsState> {
  @override
  As3SymptomsState build() => const As3SymptomsState();

  void setSymptomQuery(String value) =>
      state = state.copyWith(symptomQuery: value);

  void chooseSuggestion(String value) =>
      state = state.copyWith(symptomQuery: value);

  void addSymptom(String value) {
    final String symptom = value.trim();
    if (symptom.isEmpty || state.symptoms.contains(symptom)) return;
    state = state.copyWith(
      symptoms: <String>[...state.symptoms, symptom],
      symptomQuery: '',
    );
  }

  void removeSymptom(String symptom) => state = state.copyWith(
        symptoms: state.symptoms.where((String s) => s != symptom).toList(),
      );

  void toggleLocation(String location) => state = state.copyWith(
        selectedLocations: _toggle(state.selectedLocations, location),
      );

  void setMetric(As3SymptomMetric metric) =>
      state = state.copyWith(metric: metric);

  void decrement() {
    if (state.metric == As3SymptomMetric.severity) {
      final int next = state.severity - 1;
      if (next < 1) return;
      state = state.copyWith(severity: next);
      return;
    }
    final int next = state.durationIndex - 1;
    if (next < 0) return;
    state = state.copyWith(durationIndex: next);
  }

  void increment() {
    if (state.metric == As3SymptomMetric.severity) {
      final int next = state.severity + 1;
      if (next > 10) return;
      state = state.copyWith(severity: next);
      return;
    }
    final int next = state.durationIndex + 1;
    if (next >= As3SymptomsState.durations.length) return;
    state = state.copyWith(durationIndex: next);
  }

  void toggleTrigger(String trigger) => state = state.copyWith(
        selectedTriggers: _toggle(state.selectedTriggers, trigger),
      );

  void setTriggerDraft(String value) =>
      state = state.copyWith(triggerDraft: value);

  void toggleTriggerInput() => state = state.copyWith(
        triggerInputOpen: !state.triggerInputOpen,
        triggerDraft: '',
      );

  void addCustomTrigger(String value) {
    final String trigger = value.trim();
    if (trigger.isEmpty) return;
    final List<String> custom = List<String>.from(state.customTriggers);
    if (!custom.contains(trigger)) custom.add(trigger);
    final List<String> selected = List<String>.from(state.selectedTriggers);
    if (!selected.contains(trigger)) selected.add(trigger);
    state = state.copyWith(
      customTriggers: custom,
      selectedTriggers: selected,
      triggerDraft: '',
      triggerInputOpen: false,
    );
  }

  void toggleNotes() => state = state.copyWith(notesOpen: !state.notesOpen);

  void setNotes(String value) => state = state.copyWith(notes: value);

  /// Restores symptoms intake state to clean initial values.
  void reset() => state = const As3SymptomsState();

  List<String> _toggle(List<String> items, String value) {
    final List<String> updated = List<String>.from(items);
    if (updated.contains(value)) {
      updated.remove(value);
    } else {
      updated.add(value);
    }
    return updated;
  }
}

final as3SymptomsProvider =
    NotifierProvider<As3SymptomsController, As3SymptomsState>(
  As3SymptomsController.new,
);
