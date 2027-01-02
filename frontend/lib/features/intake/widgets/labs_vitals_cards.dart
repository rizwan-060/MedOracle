import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../providers/as4_labs_vitals_provider.dart';
import '../../../core/theme/app_text.dart';

class LabsAccordionCard extends StatelessWidget {
  const LabsAccordionCard({
    super.key,
    required this.title,
    required this.status,
    required this.open,
    required this.onToggle,
    required this.child,
  });

  final String title;
  final String status;
  final bool open;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 350,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.intakeSlateDark.withValues(alpha: 0.38),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.headerText.withValues(alpha: 0.45),
            offset: const Offset(0, 12),
            blurRadius: 28,
            spreadRadius: -16,
          ),
          BoxShadow(
            color: AppColors.headerText.withValues(alpha: 0.06),
            offset: const Offset(0, 2),
            blurRadius: 6,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(
                        height: 24,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            title,
                            maxLines: 1,
                            style: AppText.newsreader(
                              size: 21,
                              weight: FontWeight.w600,
                              color: AppColors.intakeInk,
                              height: 24 / 21,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 19,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            status,
                            maxLines: 1,
                            style: AppText.lexend(
                              size: 12.5,
                              weight: FontWeight.w400,
                              color: AppColors.intakeSlateDark,
                              height: 18.75 / 12.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _TogglePill(open: open, onTap: onToggle),
              ],
            ),
          ),
          if (open) ...<Widget>[
            const SizedBox(height: 16),
            Container(
              height: 1,
              color: AppColors.intakeSlateDark.withValues(alpha: 0.32),
            ),
            const SizedBox(height: 16),
            child,
          ],
        ],
      ),
    );
  }
}

class _TogglePill extends StatelessWidget {
  const _TogglePill({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 83,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: AppColors.intakeSlateDark.withValues(alpha: 0.70),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                open ? Icons.expand_less : Icons.expand_more,
                size: 16,
                color: AppColors.intakeSlateDarkest,
              ),
              const SizedBox(width: 3),
              Text(
                open ? 'Close' : 'Open',
                style: AppText.lexend(
                  size: 13,
                  weight: FontWeight.w500,
                  color: AppColors.intakeSlateDarkest,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HeartVitalsContent extends StatelessWidget {
  const HeartVitalsContent({
    super.key,
    required this.systolic,
    required this.diastolic,
    required this.onChange,
  });

  final int systolic;
  final int diastolic;
  final void Function({required bool systolic, required int delta}) onChange;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _VitalStepper(
          label: 'Systolic',
          value: systolic,
          onDecrement: () => onChange(systolic: true, delta: -1),
          onIncrement: () => onChange(systolic: true, delta: 1),
        ),
        const SizedBox(height: 12),
        _VitalStepper(
          label: 'Diastolic',
          value: diastolic,
          onDecrement: () => onChange(systolic: false, delta: -1),
          onIncrement: () => onChange(systolic: false, delta: 1),
        ),
      ],
    );
  }
}

class _VitalStepper extends StatelessWidget {
  const _VitalStepper({
    required this.label,
    required this.value,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String label;
  final int value;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          height: 20,
          child: Text(
            label,
            style: AppText.lexend(
              size: 14,
              weight: FontWeight.w500,
              color: AppColors.intakeSlateDarkest,
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              _RoundButton(
                icon: Icons.remove,
                filled: false,
                onTap: onDecrement,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  Text(
                    '$value',
                    style: AppText.lexend(
                      size: 32,
                      weight: FontWeight.w600,
                      color: AppColors.intakeSlateDarkest,
                      height: 32 / 32,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'mmHg',
                    style: AppText.lexend(
                      size: 13,
                      weight: FontWeight.w500,
                      color: AppColors.intakeSlateDark,
                    ),
                  ),
                ],
              ),
              _RoundButton(
                icon: Icons.add,
                filled: true,
                onTap: onIncrement,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.filled,
    required this.onTap,
  });

  final IconData icon;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: filled ? AppColors.headerText : AppColors.cardSurface,
          shape: BoxShape.circle,
          border: filled
              ? null
              : Border.all(color: AppColors.headerText, width: 1),
        ),
        child: Icon(
          icon,
          size: 22,
          color: filled ? AppColors.cardSurface : AppColors.headerText,
        ),
      ),
    );
  }
}

class BloodTestContent extends StatelessWidget {
  const BloodTestContent({
    super.key,
    required this.fields,
    required this.controllers,
    required this.onChanged,
  });

  final List<As4BloodField> fields;
  final List<TextEditingController> controllers;
  final ValueChanged<String> Function(int index) onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < fields.length; i++)
          _BloodFieldRow(
            field: fields[i],
            controller: controllers[i],
            onChanged: (String value) => onChanged(i)(value),
          ),
      ],
    );
  }
}

class _BloodFieldRow extends StatelessWidget {
  const _BloodFieldRow({
    required this.field,
    required this.controller,
    required this.onChanged,
  });

  final As4BloodField field;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 123,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: 20,
            child: Text(
              field.label,
              style: AppText.lexend(
                size: 14,
                weight: FontWeight.w500,
                color: AppColors.intakeSlateDarkest,
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 40,
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                hintText: 'Tap to enter',
                hintStyle: AppText.lexend(
                  size: 13,
                  weight: FontWeight.w400,
                  color: AppColors.intakeSlateDark,
                ),
                suffix: Text(
                  field.unit,
                  style: AppText.lexend(
                    size: 13,
                    weight: FontWeight.w500,
                    color: AppColors.intakeSlateDark,
                  ),
                ),
                border: _underline,
                enabledBorder: _underline,
                focusedBorder: _underline,
                contentPadding: EdgeInsets.zero,
                isDense: true,
              ),
              style: AppText.lexend(
                size: 14,
                weight: FontWeight.w500,
                color: AppColors.intakeSlateDarkest,
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 18,
            child: Text(
              field.reference,
              style: AppText.lexend(
                size: 12,
                weight: FontWeight.w400,
                color: AppColors.intakeSlateDark,
                height: 18 / 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  UnderlineInputBorder get _underline => UnderlineInputBorder(
        borderSide: BorderSide(
          color: AppColors.intakeSlateDark.withValues(alpha: 0.70),
          width: 2,
        ),
      );
}

class LabDetailsContent extends StatelessWidget {
  const LabDetailsContent({
    super.key,
    required this.testDate,
    required this.labClinic,
    required this.clinicController,
    required this.uploadedFileName,
    required this.onPickDate,
    required this.onClinicChanged,
    required this.onUpload,
    required this.onRemove,
  });

  final String testDate;
  final String labClinic;
  final TextEditingController clinicController;
  final String uploadedFileName;
  final VoidCallback onPickDate;
  final ValueChanged<String> onClinicChanged;
  final VoidCallback onUpload;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPickDate,
          child: SizedBox(
            height: 40,
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: AppColors.intakeSlateDark.withValues(alpha: 0.70),
                    width: 2,
                  ),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      testDate.isEmpty ? 'Tap to select date' : testDate,
                      style: AppText.lexend(
                        size: 14,
                        weight: FontWeight.w500,
                        color: testDate.isEmpty
                            ? AppColors.intakeSlateDark
                            : AppColors.intakeSlateDarkest,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.calendar_today,
                    size: 16,
                    color: AppColors.intakeSlateDark,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 40,
          child: TextField(
            controller: clinicController,
            onChanged: onClinicChanged,
            decoration: InputDecoration(
              hintText: 'Tap to enter',
              hintStyle: AppText.lexend(
                size: 13,
                weight: FontWeight.w400,
                color: AppColors.intakeSlateDark,
              ),
              border: _underline,
              enabledBorder: _underline,
              focusedBorder: _underline,
              contentPadding: EdgeInsets.zero,
              isDense: true,
            ),
            style: AppText.lexend(
              size: 14,
              weight: FontWeight.w500,
              color: AppColors.intakeSlateDarkest,
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (uploadedFileName.isEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onUpload,
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.cardSurface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.headerText),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.upload_file,
                      size: 16,
                      color: AppColors.headerText,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Upload report',
                      style: AppText.lexend(
                        size: 13,
                        weight: FontWeight.w500,
                        color: AppColors.intakeSlateDarkest,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: AppColors.intakeSlateDark.withValues(alpha: 0.70),
              ),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    uploadedFileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.lexend(
                      size: 13,
                      weight: FontWeight.w500,
                      color: AppColors.intakeSlateDarkest,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onRemove,
                  child: Text(
                    'Remove',
                    style: AppText.lexend(
                      size: 13,
                      weight: FontWeight.w600,
                      color: AppColors.intakeSlateDarkest,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  UnderlineInputBorder get _underline => UnderlineInputBorder(
        borderSide: BorderSide(
          color: AppColors.intakeSlateDark.withValues(alpha: 0.70),
          width: 2,
        ),
      );
}
