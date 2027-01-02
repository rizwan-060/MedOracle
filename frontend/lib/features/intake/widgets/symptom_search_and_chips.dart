import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';

class SymptomSearchAndChips extends StatelessWidget {
  const SymptomSearchAndChips({
    super.key,
    required this.controller,
    required this.symptoms,
    required this.suggestions,
    required this.onQueryChanged,
    required this.onAdd,
    required this.onSuggestionTap,
    required this.onRemove,
  });

  final TextEditingController controller;
  final List<String> symptoms;
  final List<String> suggestions;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onAdd;
  final ValueChanged<String> onSuggestionTap;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          width: 342,
          height: 56,
          child: Container(
            padding: const EdgeInsets.only(left: 18, right: 8),
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: AppColors.intakeSlateDark.withValues(alpha: 0.38),
              ),
            ),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.search,
                  size: 20,
                  color: AppColors.intakeSlateDark,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: controller,
                    onChanged: onQueryChanged,
                    onSubmitted: (_) => onAdd(),
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      hintText: 'Search symptoms...',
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
                      weight: FontWeight.w400,
                      color: AppColors.intakeSlateDarkest,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onAdd,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: AppColors.primaryAccent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.add,
                      size: 22,
                      color: AppColors.cardSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (suggestions.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final String suggestion in suggestions)
                SizedBox(
                  height: 32,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSuggestionTap(suggestion),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Text(
                          suggestion,
                          style: AppText.lexend(
                            size: 13,
                            weight: FontWeight.w400,
                            color: AppColors.intakeSlateDark,
                            height: 18 / 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        SizedBox(
          height: 18,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Type a symptom, then tap + to add it.',
              maxLines: 1,
              style: AppText.lexend(
                size: 13,
                weight: FontWeight.w400,
                color: AppColors.intakeSlateDark,
                height: 18 / 13,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final String symptom in symptoms)
              _SymptomChip(
                label: symptom,
                onRemove: () => onRemove(symptom),
              ),
          ],
        ),
      ],
    );
  }
}

class _SymptomChip extends StatelessWidget {
  const _SymptomChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 39,
      padding: const EdgeInsets.only(left: 14, right: 10),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.intakeSlateDark.withValues(alpha: 0.70),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            maxLines: 1,
            style: AppText.lexend(
              size: 14,
              weight: FontWeight.w500,
              color: AppColors.intakeSlateDarkest,
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onRemove,
            child: const Icon(
              Icons.close,
              size: 12,
              color: AppColors.intakeSlateDarkest,
            ),
          ),
        ],
      ),
    );
  }
}
