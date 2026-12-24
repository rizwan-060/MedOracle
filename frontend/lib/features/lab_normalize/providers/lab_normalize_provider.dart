import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/widgets/module_state_views.dart';
import '../data/lab_normalize_api.dart';
import '../models/lab_normalize_models.dart';

class LabNormalizeState {
  const LabNormalizeState({
    this.preview,
    this.isNormalizing = false,
    this.isSaving = false,
    this.saved = false,
    this.error,
  });

  final BiomarkerNormalizeResult? preview;
  final bool isNormalizing;
  final bool isSaving;
  final bool saved;
  final String? error;

  LabNormalizeState copyWith({
    BiomarkerNormalizeResult? preview,
    bool clearPreview = false,
    bool? isNormalizing,
    bool? isSaving,
    bool? saved,
    String? error,
    bool clearError = false,
  }) {
    return LabNormalizeState(
      preview: clearPreview ? null : (preview ?? this.preview),
      isNormalizing: isNormalizing ?? this.isNormalizing,
      isSaving: isSaving ?? this.isSaving,
      saved: saved ?? this.saved,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Parses pasted lines like `Fasting B.S.: 6.1 mmol/L` or `HbA1c, 5.8, %`.
List<Map<String, dynamic>> parseLabLines(String text) {
  final items = <Map<String, dynamic>>[];
  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (line.contains(',')) {
      final parts = line.split(',').map((e) => e.trim()).toList();
      if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
        items.add(<String, dynamic>{
          'label': parts[0],
          'value': parts[1],
          if (parts.length >= 3 && parts[2].isNotEmpty) 'unit': parts[2],
        });
        continue;
      }
    }
    final colonMatch = RegExp(r'^([^:=]+)[:=]\s*([^\s]+)(?:\s+(.+))?$').firstMatch(line);
    if (colonMatch != null) {
      final label = colonMatch.group(1)!.trim();
      final value = colonMatch.group(2)!.trim();
      final unit = colonMatch.group(3)?.trim();
      items.add(<String, dynamic>{
        'label': label,
        'value': value,
        if (unit != null && unit.isNotEmpty) 'unit': unit,
      });
    }
  }
  return items;
}

class LabNormalizeNotifier extends Notifier<LabNormalizeState> {
  @override
  LabNormalizeState build() {
    ref.watch(authControllerProvider);
    return const LabNormalizeState();
  }

  Future<bool> previewNormalization({
    required String rawText,
    String? labName,
    String? reportDate,
  }) async {
    if (!ref.read(authControllerProvider).isAuthenticated) {
      state = state.copyWith(error: 'Please sign in to normalize lab text.');
      return false;
    }
    final items = parseLabLines(rawText);
    if (items.isEmpty) {
      state = state.copyWith(
        error: 'Enter at least one line like "Fasting Glucose: 5.8 mmol/L".',
      );
      return false;
    }
    if (state.isNormalizing) return false;
    state = state.copyWith(
      isNormalizing: true,
      clearError: true,
      saved: false,
    );
    try {
      final result = await ref.read(labNormalizeApiProvider).normalize(
            extractedItems: items,
            labName: labName,
            reportDate: reportDate,
          );
      state = state.copyWith(preview: result, isNormalizing: false);
      return true;
    } catch (e) {
      state = state.copyWith(
        isNormalizing: false,
        error: formatApiError(e),
      );
      return false;
    }
  }

  Future<bool> confirmAndSave({
    required String testDate,
    String? labName,
  }) async {
    final p = state.preview;
    if (p == null || p.canonicalBiomarkersDict.isEmpty) {
      state = state.copyWith(
        error: 'No normalized biomarkers available to save.',
      );
      return false;
    }
    if (state.isSaving) return false;
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      await ref.read(labNormalizeApiProvider).saveNormalizedLab(
            testDate: testDate,
            labName: labName,
            biomarkers: p.canonicalBiomarkersDict,
          );
      state = state.copyWith(isSaving: false, saved: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        isSaving: false,
        error: formatApiError(e),
      );
      return false;
    }
  }
}

final labNormalizeProvider =
    NotifierProvider<LabNormalizeNotifier, LabNormalizeState>(
  LabNormalizeNotifier.new,
);
