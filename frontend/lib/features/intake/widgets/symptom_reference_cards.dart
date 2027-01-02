import 'dart:ui' show PathMetric, PathMetrics;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../providers/as3_symptoms_provider.dart';
import '../../../core/theme/app_text.dart';

class SymptomsDivider extends StatelessWidget {
  const SymptomsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 342,
      height: 2,
      decoration: BoxDecoration(
        color: AppColors.headerText,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class SeverityDurationCard extends StatelessWidget {
  const SeverityDurationCard({
    super.key,
    required this.metric,
    required this.value,
    required this.onMetricChanged,
    required this.onDecrement,
    required this.onIncrement,
  });

  final As3SymptomMetric metric;
  final String value;
  final ValueChanged<As3SymptomMetric> onMetricChanged;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 342,
      height: 215,
      padding: const EdgeInsets.all(21),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _CardHeading('Severity/Duration'),
          const SizedBox(height: 4),
          const _Subheading('Choose one, then use and + to set it.'),
          const SizedBox(height: 16),
          SizedBox(
            width: 300,
            height: 43,
            child: Container(
              padding: const EdgeInsets.all(2),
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
                    child: _Segment(
                      label: 'Severity',
                      selected: metric == As3SymptomMetric.severity,
                      onTap: () => onMetricChanged(As3SymptomMetric.severity),
                    ),
                  ),
                  Expanded(
                    child: _Segment(
                      label: 'Duration',
                      selected: metric == As3SymptomMetric.duration,
                      onTap: () => onMetricChanged(As3SymptomMetric.duration),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                _CircleButton(
                  icon: Icons.remove,
                  filled: false,
                  onTap: onDecrement,
                ),
                SizedBox(
                  width: 170,
                  height: 40,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: AppText.lexend(
                        size: 40,
                        weight: FontWeight.w600,
                        color: AppColors.intakeSlateDarkest,
                        height: 40 / 40,
                      ),
                    ),
                  ),
                ),
                _CircleButton(
                  icon: Icons.add,
                  filled: true,
                  onTap: onIncrement,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TriggersCard extends StatelessWidget {
  const TriggersCard({
    super.key,
    required this.selected,
    required this.customTriggers,
    required this.inputOpen,
    required this.draftController,
    this.triggerFocusNode,
    this.triggerInputKey,
    required this.onToggle,
    required this.onToggleInput,
    required this.onDraftChanged,
    required this.onAdd,
  });

  final List<String> selected;
  final List<String> customTriggers;
  final bool inputOpen;
  final TextEditingController draftController;
  final FocusNode? triggerFocusNode;
  final Key? triggerInputKey;
  final ValueChanged<String> onToggle;
  final VoidCallback onToggleInput;
  final ValueChanged<String> onDraftChanged;
  final ValueChanged<String> onAdd;

  static const List<String> presets = <String>[
    'Stress',
    'Activity',
    'Lack of sleep',
    'Food',
    'Weather',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 342,
      constraints: const BoxConstraints(minHeight: 187),
      padding: const EdgeInsets.all(21),
      decoration: _cardDecoration,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const _CardHeading('Triggers'),
          const SizedBox(height: 4),
          const _Subheading('Optional. Tap any that apply, or add your own.'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String trigger in presets)
                _TriggerChip(
                  label: trigger,
                  selected: selected.contains(trigger),
                  onTap: () => onToggle(trigger),
                ),
              for (final String trigger in customTriggers)
                _TriggerChip(
                  label: trigger,
                  selected: selected.contains(trigger),
                  onTap: () => onToggle(trigger),
                ),
              if (inputOpen)
                SizedBox(
                  key: triggerInputKey,
                  width: 120,
                  height: 38,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.cardSurface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.headerText),
                    ),
                    child: TextField(
                      controller: draftController,
                      focusNode: triggerFocusNode,
                      onChanged: onDraftChanged,
                      onSubmitted: onAdd,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: 'Add trigger',
                        hintStyle: AppText.lexend(
                          size: 13,
                          weight: FontWeight.w400,
                          color: AppColors.intakeSlateDark.withValues(alpha: 0.55),
                        ),
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                      ),
                      style: AppText.lexend(
                        size: 13,
                        weight: FontWeight.w500,
                        color: AppColors.intakeSlateDarkest,
                      ),
                    ),
                  ),
                )
              else
                _AddTriggerPill(onTap: onToggleInput),
            ],
          ),
        ],
      ),
    );
  }
}

class NotesPill extends StatelessWidget {
  const NotesPill({
    super.key,
    required this.open,
    required this.controller,
    this.focusNode,
    required this.onToggle,
    required this.onChanged,
  });

  final bool open;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final VoidCallback onToggle;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 342,
      height: 48,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.headerText, width: 2),
        ),
        child: open
            ? TextField(
                controller: controller,
                focusNode: focusNode,
                onChanged: onChanged,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: 'Additional notes',
                  hintStyle: AppText.lexend(
                    size: 14,
                    weight: FontWeight.w400,
                    color: AppColors.intakeSlateDark.withValues(alpha: 0.55),
                  ),
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                ),
                style: AppText.lexend(
                  size: 14,
                  weight: FontWeight.w500,
                  color: AppColors.intakeSlateDarkest,
                ),
              )
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onToggle,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: RichText(
                    maxLines: 1,
                    text: TextSpan(
                      children: <TextSpan>[
                        TextSpan(
                          text: '+ Add additional notes',
                          style: AppText.lexend(
                            size: 14,
                            weight: FontWeight.w500,
                            color: AppColors.intakeSlateDarkest,
                          ),
                        ),
                        TextSpan(
                          text: ' (Optional)',
                          style: AppText.lexend(
                            size: 14,
                            weight: FontWeight.w500,
                            color: AppColors.intakeSlateDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

BoxDecoration get _cardDecoration => BoxDecoration(
      color: AppColors.cardSurface,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: AppColors.intakeSlateDark.withValues(alpha: 0.38),
      ),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: AppColors.headerText.withValues(alpha: 0.40),
          offset: const Offset(0, 10),
          blurRadius: 26,
          spreadRadius: -14,
        ),
      ],
    );

class _CardHeading extends StatelessWidget {
  const _CardHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          maxLines: 1,
          style: AppText.newsreader(
            size: 20,
            weight: FontWeight.w600,
            color: AppColors.intakeInk,
            height: 24 / 20,
          ),
        ),
      ),
    );
  }
}

class _Subheading extends StatelessWidget {
  const _Subheading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 18,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          maxLines: 1,
          style: AppText.lexend(
            size: 13,
            weight: FontWeight.w400,
            color: AppColors.intakeSlateDark,
            height: 18 / 13,
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.headerText : AppColors.cardSurface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: AppText.lexend(
            size: 14,
            weight: FontWeight.w500,
            color: selected ? AppColors.cardSurface : AppColors.headerText,
          ),
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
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

class _TriggerChip extends StatelessWidget {
  const _TriggerChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.headerText : AppColors.cardSurface,
          borderRadius: BorderRadius.circular(999),
          border: selected
              ? null
              : Border.all(
                  color: AppColors.headerText.withValues(alpha: 0.30),
                ),
        ),
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            style: AppText.lexend(
              size: 13,
              weight: FontWeight.w500,
              color: selected ? AppColors.cardSurface : AppColors.headerText,
            ),
          ),
        ),
      ),
    );
  }
}

class _AddTriggerPill extends StatelessWidget {
  const _AddTriggerPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 100,
        height: 38,
        child: CustomPaint(
          painter: const _DashedPillPainter(),
          child: Center(
            child: Text(
              '+ Add trigger',
              maxLines: 1,
              style: AppText.lexend(
                size: 13,
                weight: FontWeight.w500,
                color: AppColors.intakeSlateDarkest,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedPillPainter extends CustomPainter {
  const _DashedPillPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final RRect pill = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    final Path path = Path()..addRRect(pill);
    final PathMetrics metrics = path.computeMetrics();
    final Paint paint = Paint()
      ..color = AppColors.headerText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (final PathMetric metric in metrics) {
      double distance = 0;
      while (distance < metric.length) {
        final double end = (distance + 5).clamp(0, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPillPainter oldDelegate) => false;
}
