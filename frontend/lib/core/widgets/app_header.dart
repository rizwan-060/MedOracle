import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// Shared 207px slate curved header matching `medoracle-common/SKILL.md`.
///
/// Includes top 52px clearance for the status bar, so screens using [AppHeader]
/// should not wrap it inside a top [SafeArea].
class AppHeader extends StatelessWidget {
  const AppHeader({
    super.key,
    required this.title,
    this.subtitle = '',
    this.backRoute,
    this.onBack,
    this.stepsDone,
    this.stepsTotal,
    this.autosaved = false,
  });

  final String title;
  final String subtitle;
  final String? backRoute;
  final VoidCallback? onBack;
  final int? stepsDone;
  final int? stepsTotal;
  final bool autosaved;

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

  @override
  Widget build(BuildContext context) {
    final bool canGoBack = onBack != null || backRoute != null;
    final bool showSteps = stepsTotal != null && stepsTotal! > 0;

    return Container(
      constraints: const BoxConstraints(minHeight: 207),
      padding: const EdgeInsets.fromLTRB(24, 52, 24, 29),
      decoration: const BoxDecoration(
        color: AppColors.slate,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(40)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              _HeaderBackButton(
                onTap: canGoBack ? () => _handleBack(context) : null,
              ),
              Expanded(
                child: showSteps
                    ? Center(
                        child: _HeaderProgressBars(
                          done: stepsDone ?? 0,
                          total: stepsTotal!,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: 44, height: 44),
            ],
          ),
          const SizedBox(height: 28),
          SizedBox(
            height: 28,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                title,
                maxLines: 1,
                style: AppText.headerTitle(),
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 20,
            child: autosaved
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.check,
                          size: 14,
                          color: AppColors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          subtitle.isNotEmpty ? subtitle : 'Autosaved',
                          maxLines: 1,
                          style: AppText.headerSubtitle(),
                        ),
                      ],
                    ),
                  )
                : subtitle.isNotEmpty
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          style: AppText.headerSubtitle(),
                        ),
                      )
                    : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _HeaderBackButton extends StatelessWidget {
  const _HeaderBackButton({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: 'Back',
      child: SizedBox(
        width: 44,
        height: 44,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: onTap == null ? 0.4 : 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.white, width: 1.5),
                ),
                child: const Center(
                  child: Icon(
                    Icons.chevron_left,
                    size: 22,
                    color: AppColors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderProgressBars extends StatelessWidget {
  const _HeaderProgressBars({
    required this.done,
    required this.total,
  });

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 150),
      child: SizedBox(
        height: 4,
        child: Row(
          children: List<Widget>.generate(total * 2 - 1, (int index) {
            if (index.isOdd) return const SizedBox(width: 6);
            final int stepIndex = index ~/ 2;
            return Expanded(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: stepIndex < done
                      ? AppColors.white
                      : AppColors.white.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
