import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// Shared 69px footer bar matching `medoracle-common/SKILL.md`.
///
/// Renders a white surface with a 1px top border, a 114x44 outline "Back" pill
/// on the left, and a 224x44 filled primary action pill on the right. Uses flex
/// ratios so narrow viewports (e.g. 360px) scale cleanly without overflow.
class AppFooter extends StatelessWidget {
  const AppFooter({
    super.key,
    required this.nextLabel,
    this.backLabel = 'Back',
    this.backRoute,
    this.nextRoute,
    this.onBack,
    this.onNext,
    this.nextEnabled = true,
    this.nextColor = AppColors.terracotta,
    this.topBorderColor = AppColors.line,
    this.backBorderColor = AppColors.lineBlue,
    this.backTextColor = AppColors.lineBlue,
  });

  final String backLabel;
  final String nextLabel;
  final String? backRoute;
  final String? nextRoute;
  final VoidCallback? onBack;
  final VoidCallback? onNext;
  final bool nextEnabled;
  final Color nextColor;
  final Color topBorderColor;
  final Color backBorderColor;
  final Color backTextColor;

  void _handleBack(BuildContext context) {
    final VoidCallback? cb = onBack;
    if (cb != null) {
      cb();
      return;
    }
    final String? route = backRoute;
    if (route != null) {
      context.go(route);
    }
  }

  void _handleNext(BuildContext context) {
    if (!nextEnabled) return;
    final VoidCallback? cb = onNext;
    if (cb != null) {
      cb();
      return;
    }
    final String? route = nextRoute;
    if (route != null) {
      context.go(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool canGoBack = onBack != null || backRoute != null;
    final bool canGoNext = nextEnabled && (onNext != null || nextRoute != null);

    return Container(
      height: 69,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border(
          top: BorderSide(color: topBorderColor, width: 1),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 114,
            child: SizedBox(
              height: 44,
              child: _FooterPill(
                label: backLabel,
                fill: AppColors.white,
                border: Border.all(color: backBorderColor, width: 1),
                style: AppText.footerBack(color: backTextColor),
                onTap: canGoBack ? () => _handleBack(context) : null,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 224,
            child: SizedBox(
              height: 44,
              child: _FooterPill(
                label: nextLabel,
                fill: nextEnabled
                    ? nextColor
                    : AppColors.line.withValues(alpha: 0.60),
                style: AppText.footerNext(
                  color: nextEnabled ? AppColors.white : AppColors.grey,
                ),
                onTap: canGoNext ? () => _handleNext(context) : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterPill extends StatelessWidget {
  const _FooterPill({
    required this.label,
    required this.fill,
    required this.style,
    required this.onTap,
    this.border,
  });

  final String label;
  final Color fill;
  final TextStyle style;
  final VoidCallback? onTap;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Ink(
          decoration: ShapeDecoration(
            color: fill,
            shape: StadiumBorder(
              side: border is Border
                  ? (border! as Border).top
                  : BorderSide.none,
            ),
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: style,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
