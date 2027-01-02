import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../providers/clinical_status_provider.dart';
import '../../../core/theme/app_text.dart';

enum ClinicalStatusSheetKind { surgery, allergy, notes }

/// Opens the keyboard-aware bottom sheet used by the done-state detail tiles.
Future<void> showClinicalStatusSheet({
  required BuildContext context,
  required ClinicalStatusSheetKind kind,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.cardSurface,
    barrierColor: AppColors.intakeInk.withValues(alpha: 0.45),
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.only(
        topLeft: Radius.circular(24),
        topRight: Radius.circular(24),
      ),
    ),
    builder: (BuildContext context) => ClinicalStatusEditorSheet(kind: kind),
  );
}

class ClinicalStatusEditorSheet extends ConsumerStatefulWidget {
  const ClinicalStatusEditorSheet({super.key, required this.kind});

  final ClinicalStatusSheetKind kind;

  @override
  ConsumerState<ClinicalStatusEditorSheet> createState() =>
      _ClinicalStatusEditorSheetState();
}

class _ClinicalStatusEditorSheetState
    extends ConsumerState<ClinicalStatusEditorSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.kind == ClinicalStatusSheetKind.notes
          ? ref.read(clinicalStatusProvider).notes
          : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _title => switch (widget.kind) {
        ClinicalStatusSheetKind.surgery => 'Add past surgery',
        ClinicalStatusSheetKind.allergy => 'Add allergy',
        ClinicalStatusSheetKind.notes => 'Additional notes',
      };

  String get _subtitle => switch (widget.kind) {
        ClinicalStatusSheetKind.surgery =>
          'Operations or procedures you have had.',
        ClinicalStatusSheetKind.allergy =>
          'Anything that gives you a reaction.',
        ClinicalStatusSheetKind.notes => '',
      };

  String get _hint => switch (widget.kind) {
        ClinicalStatusSheetKind.surgery => 'e.g., Appendectomy',
        ClinicalStatusSheetKind.allergy => 'e.g., Penicillin',
        ClinicalStatusSheetKind.notes => 'Add any additional details...',
      };

  void _add() {
    final String value = _controller.text.trim();
    if (value.isEmpty) return;
    final ClinicalStatusController controller =
        ref.read(clinicalStatusProvider.notifier);
    if (widget.kind == ClinicalStatusSheetKind.surgery) {
      controller.addSurgery(value);
    } else if (widget.kind == ClinicalStatusSheetKind.allergy) {
      controller.addAllergy(value);
    }
    _controller.clear();
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final ClinicalStatusState state = ref.watch(clinicalStatusProvider);
    final bool isNotes = widget.kind == ClinicalStatusSheetKind.notes;
    final List<String> items = switch (widget.kind) {
      ClinicalStatusSheetKind.surgery => state.surgeries,
      ClinicalStatusSheetKind.allergy => state.allergies,
      ClinicalStatusSheetKind.notes => const <String>[],
    };
    final double viewInsetsBottom = MediaQuery.of(context).viewInsets.bottom;
    final double maxHeight = MediaQuery.of(context).size.height * 0.85;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsetsBottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: 24,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _title,
                    maxLines: 1,
                    style: AppText.lexend(
                      size: 17,
                      weight: FontWeight.w700,
                      color: AppColors.intakeInk,
                    ),
                  ),
                ),
              ),
              if (_subtitle.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                SizedBox(
                  height: 18,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _subtitle,
                      maxLines: 1,
                      style: AppText.lexend(
                        size: 13,
                        weight: FontWeight.w400,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (isNotes)
                TextField(
                  controller: _controller,
                  minLines: 4,
                  maxLines: 6,
                  onChanged: ref.read(clinicalStatusProvider.notifier).setNotes,
                  decoration: _fieldDecoration(_hint),
                  style: AppText.lexend(
                    size: 13.5,
                    weight: FontWeight.w400,
                    color: AppColors.intakeInk,
                    height: 20 / 13.5,
                  ),
                )
              else
                SizedBox(
                  height: 48,
                  child: TextField(
                    controller: _controller,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _add(),
                    decoration: _fieldDecoration(_hint),
                    style: AppText.lexend(
                      size: 13,
                      weight: FontWeight.w500,
                      color: AppColors.intakeInk,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              if (!isNotes && items.isNotEmpty) ...<Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: items
                      .map(
                        (String item) => _Chip(
                          label: item,
                          onRemove: () {
                            if (widget.kind == ClinicalStatusSheetKind.surgery) {
                              ref
                                  .read(clinicalStatusProvider.notifier)
                                  .removeSurgery(item);
                            } else {
                              ref
                                  .read(clinicalStatusProvider.notifier)
                                  .removeAllergy(item);
                            }
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 16),
              ] else if (!isNotes)
                const SizedBox(height: 36)
              else
                const SizedBox(height: 16),
              if (!isNotes)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: _SheetButton(
                          label: 'Add',
                          fill: AppColors.headerText,
                          textColor: AppColors.cardSurface,
                          onTap: _add,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: _SheetButton(
                          label: 'Done',
                          fill: AppColors.cardSurface,
                          textColor: AppColors.headerText,
                          border: Border.all(color: AppColors.intakeButtonLine),
                          onTap: _close,
                        ),
                      ),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: _SheetButton(
                    label: 'Done',
                    fill: AppColors.cardSurface,
                    textColor: AppColors.headerText,
                    border: Border.all(color: AppColors.intakeButtonLine),
                    onTap: _close,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    final OutlineInputBorder border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: AppColors.intakeButtonLine, width: 1),
    );
    return InputDecoration(
      filled: true,
      fillColor: AppColors.cardSurface,
      hintText: hint,
      hintStyle: AppText.lexend(
        size: 13,
        weight: FontWeight.w400,
        color: AppColors.textMuted,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: border,
      focusedBorder: border,
      border: border,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 30,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: AppColors.secondarySurface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: AppText.lexend(
              size: 12,
              weight: FontWeight.w600,
              color: AppColors.intakeSlateDark,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onRemove,
            child: const Padding(
              padding: EdgeInsets.all(3),
              child: Icon(
                Icons.close,
                size: 12,
                color: AppColors.intakeButtonLine,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.label,
    required this.fill,
    required this.textColor,
    required this.onTap,
    this.border,
  });

  final String label;
  final Color fill;
  final Color textColor;
  final VoidCallback onTap;
  final Border? border;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(999),
            border: border,
          ),
          child: Text(
            label,
            style: AppText.lexend(
              size: 14,
              weight: FontWeight.w700,
              color: textColor,
            ),
          ),
        ),
      ),
    );
  }
}
