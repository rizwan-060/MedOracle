import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/module_state_views.dart';
import '../providers/lab_normalize_provider.dart';

/// Paste lab text rows, preview normalized values, confirm before saving.
class LabNormalizeScreen extends ConsumerStatefulWidget {
  const LabNormalizeScreen({super.key});

  @override
  ConsumerState<LabNormalizeScreen> createState() => _LabNormalizeScreenState();
}

class _LabNormalizeScreenState extends ConsumerState<LabNormalizeScreen> {
  final _textController = TextEditingController();
  final _labNameController = TextEditingController();
  final _dateController = TextEditingController(
    text: DateTime.now().toIso8601String().split('T').first,
  );

  @override
  void dispose() {
    _textController.dispose();
    _labNameController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final state = ref.watch(labNormalizeProvider);

    return Scaffold(
      backgroundColor: AppColors.canvasBackground,
      appBar: AppBar(
        backgroundColor: AppColors.canvasBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.headerText,
        title: Text(
          'Normalize Lab Text',
          style: AppTextStyles.instrumentSerif(
            fontSize: 28,
            color: AppColors.headerText,
          ),
        ),
      ),
      body: !auth.isAuthenticated
          ? ModuleSignedOutView(
              message: 'Sign in to normalize and save lab biomarkers.',
              onSignIn: () => context.go(RouteNames.login),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ModuleCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          'Paste lab rows',
                          style: AppTextStyles.instrumentSerif(
                            fontSize: 24,
                            color: AppColors.headerText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'One item per line, e.g. "Fasting B.S.: 6.1 mmol/L" or "HbA1c, 5.8, %". No file upload or OCR.',
                          style: AppTextStyles.helperText,
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _labNameController,
                          decoration: moduleFieldDecoration(
                            label: 'Lab name (optional)',
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _dateController,
                          decoration: moduleFieldDecoration(
                            label: 'Report date',
                            hint: 'YYYY-MM-DD',
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _textController,
                          maxLines: 6,
                          decoration: moduleFieldDecoration(
                            label: 'Lab results',
                            hint: 'Fasting B.S.: 6.1 mmol/L\nHbA1c: 5.8 %',
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          height: 56,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryAccent,
                              foregroundColor: AppColors.cardSurface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: state.isNormalizing
                                ? null
                                : () => ref
                                    .read(labNormalizeProvider.notifier)
                                    .previewNormalization(
                                      rawText: _textController.text,
                                      labName: _labNameController.text,
                                      reportDate: _dateController.text,
                                    ),
                            child: state.isNormalizing
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.cardSurface,
                                    ),
                                  )
                                : const Text('Preview Standard Values'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (state.error != null) ...<Widget>[
                    const SizedBox(height: 16),
                    ModuleCard(
                      child: Text(
                        state.error!,
                        style: AppTextStyles.helperText.copyWith(
                          color: AppColors.primaryAccent,
                        ),
                      ),
                    ),
                  ],
                  if (state.preview != null) ...<Widget>[
                    const SizedBox(height: 24),
                    ModuleCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            'Preview (${state.preview!.normalizedCount}/${state.preview!.totalExtracted} normalized)',
                            style: AppTextStyles.instrumentSerif(
                              fontSize: 24,
                              color: AppColors.headerText,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ...state.preview!.records.map(
                            (r) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    '${r.displayName} (${r.validationStatus})',
                                    style: AppTextStyles.fieldLabel,
                                  ),
                                  Text(
                                    'Raw: ${r.originalValueRaw} ${r.originalUnit ?? ''} → Standard: ${r.normalizedValue ?? '—'} ${r.canonicalUnit}',
                                    style: AppTextStyles.helperText,
                                  ),
                                  if (r.clinicalCaveats.isNotEmpty)
                                    Text(
                                      r.clinicalCaveats.join('; '),
                                      style: AppTextStyles.helperText.copyWith(
                                        color: AppColors.alertMedium,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 56,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.headerText,
                                foregroundColor: AppColors.cardSurface,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: state.isSaving || state.saved
                                  ? null
                                  : () async {
                                      final ok = await ref
                                          .read(labNormalizeProvider.notifier)
                                          .confirmAndSave(
                                            testDate:
                                                _dateController.text.trim(),
                                            labName: _labNameController.text,
                                          );
                                      if (!context.mounted || !ok) return;
                                      ScaffoldMessenger.of(context)
                                        ..hideCurrentSnackBar()
                                        ..showSnackBar(
                                          const SnackBar(
                                            content: Text('Lab values saved.'),
                                            behavior: SnackBarBehavior.floating,
                                          ),
                                        );
                                    },
                              child: Text(
                                state.saved
                                    ? 'Saved'
                                    : (state.isSaving
                                        ? 'Saving...'
                                        : 'Confirm & Save to Records'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
