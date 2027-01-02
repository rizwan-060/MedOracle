import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';

/// Shared 350 x 500 shell for the four AS5 review cards.
class ReviewCardShell extends StatelessWidget {
  const ReviewCardShell({
    super.key,
    required this.title,
    required this.subtitle,
    required this.tabLabel,
    required this.onEdit,
    required this.body,
  });

  final String title;
  final String subtitle;
  final String tabLabel;
  final VoidCallback onEdit;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 350,
      height: 500,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.reviewCardSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.reviewCardBorder),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.reviewInk.withValues(alpha: 0.55),
            offset: const Offset(0, 22),
            blurRadius: 34,
            spreadRadius: -18,
          ),
          BoxShadow(
            color: AppColors.reviewInk.withValues(alpha: 0.12),
            offset: const Offset(0, 3),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 18, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(
                        height: 28,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            title,
                            maxLines: 1,
                            style: AppText.newsreader(
                              size: 22,
                              weight: FontWeight.w600,
                              color: AppColors.reviewInk,
                              height: 28 / 22,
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
                            subtitle,
                            maxLines: 1,
                            style: AppText.lexend(
                              size: 12.5,
                              weight: FontWeight.w400,
                              color: AppColors.headerText,
                              height: 18.75 / 12.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onEdit,
                  child: const SizedBox(
                    width: 24,
                    height: 24,
                    child: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: AppColors.headerText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
              child: body,
            ),
          ),
          Container(
            height: 25,
            color: AppColors.reviewTabStrip,
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                tabLabel,
                maxLines: 1,
                style: AppText.lexend(
                  size: 11.5,
                  weight: FontWeight.w500,
                  color: AppColors.headerText,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ReviewSectionLabel extends StatelessWidget {
  const ReviewSectionLabel({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 14,
      child: Text(
        label.toUpperCase(),
        maxLines: 1,
        style: AppText.lexend(
          size: 11.5,
          weight: FontWeight.w600,
          color: AppColors.headerText,
          spacing: 0.08 * 11.5,
        ),
      ),
    );
  }
}

class ReviewChip extends StatelessWidget {
  const ReviewChip({
    super.key,
    required this.label,
    this.terracotta = false,
  });

  final String label;
  final bool terracotta;

  @override
  Widget build(BuildContext context) {
    final Color accent = terracotta ? AppColors.terracottaAccent : AppColors.headerText;
    final Color textColor =
        terracotta ? AppColors.terracottaAccent : AppColors.reviewInk;

    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: terracotta ? 0.40 : 0.30)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: AppText.lexend(size: 13.5, weight: FontWeight.w500, color: textColor),
        ),
      ),
    );
  }
}

class ReviewDataRow extends StatelessWidget {
  const ReviewDataRow({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.showDivider = true,
    this.height = 30,
  });

  final String label;
  final String value;
  final String? unit;
  final bool showDivider;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: showDivider
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: AppColors.headerText.withValues(alpha: 0.15),
                ),
              ),
            )
          : null,
      child: Row(
        children: <Widget>[
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                style: AppText.lexend(
                  size: 13.5,
                  weight: FontWeight.w400,
                  color: AppColors.headerText,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  Text(
                    value,
                    maxLines: 1,
                    style: AppText.lexend(
                      size: 15,
                      weight: FontWeight.w600,
                      color: AppColors.reviewInk,
                    ),
                  ),
                  if (unit != null) ...<Widget>[
                    const SizedBox(width: 4),
                    Text(
                      unit!,
                      style: AppText.lexend(
                        size: 12.5,
                        weight: FontWeight.w400,
                        color: AppColors.headerText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
