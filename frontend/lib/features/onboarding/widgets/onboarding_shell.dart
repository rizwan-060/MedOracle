import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/pill_button.dart';

/// Shared native chrome for the six onboarding screens.
///
/// Wraps [AppHeader] (207px slate curved header with 6 step progress bars),
/// cream canvas body, and fixed 56px [PillButton] CTA per `medoracle-common`
/// and `medoracle-onboarding`.
class OnboardingShell extends StatelessWidget {
  const OnboardingShell({
    super.key,
    required this.step,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.onCta,
    required this.child,
    this.onBack,
    this.ctaEnabled = true,
    this.backgroundColor = AppColors.cream,
    this.contentHorizontalPadding = 20,
    this.hardCtaShadow = false,
  });

  final int step;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final VoidCallback? onCta;
  final Widget child;

  /// A null callback renders a dimmed, non-interactive back button.
  final VoidCallback? onBack;
  final bool ctaEnabled;

  /// Optional per-step visual overrides. Defaults match the shared chrome.
  final Color backgroundColor;
  final double contentHorizontalPadding;
  final bool hardCtaShadow;

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: backgroundColor,
      resizeToAvoidBottomInset: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppHeader(
            title: title,
            subtitle: subtitle,
            onBack: onBack,
            stepsDone: step,
            stepsTotal: 6,
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: contentHorizontalPadding,
              ),
              child: child,
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, 12, 24, 32 + bottomInset),
            child: PillButton(
              label: ctaLabel,
              onPressed: onCta,
              enabled: ctaEnabled,
              hardShadow: hardCtaShadow,
            ),
          ),
        ],
      ),
    );
  }
}
