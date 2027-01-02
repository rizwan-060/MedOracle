import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_footer.dart';
import '../../../core/widgets/app_header.dart';

/// Shared 207px intake header backed by [AppHeader].
class AssessmentHeader extends StatelessWidget {
  const AssessmentHeader({
    super.key,
    required this.title,
    required this.filledSteps,
    required this.onBack,
  });

  final String title;
  final int filledSteps;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return AppHeader(
      title: title,
      stepsDone: filledSteps,
      stepsTotal: 5,
      autosaved: true,
      onBack: onBack,
    );
  }
}

/// Shared 69px intake footer backed by [AppFooter].
class AssessmentFooter extends StatelessWidget {
  const AssessmentFooter({
    super.key,
    required this.ctaLabel,
    required this.ctaEnabled,
    required this.ctaColor,
    required this.onBack,
    this.onContinue,
    this.topBorderColor,
    this.backBorderColor,
  });

  final String ctaLabel;
  final bool ctaEnabled;
  final Color ctaColor;
  final VoidCallback onBack;
  final VoidCallback? onContinue;
  final Color? topBorderColor;
  final Color? backBorderColor;

  @override
  Widget build(BuildContext context) {
    return AppFooter(
      nextLabel: ctaLabel,
      nextEnabled: ctaEnabled,
      nextColor: ctaColor,
      topBorderColor: topBorderColor ?? AppColors.line,
      backBorderColor: backBorderColor ?? AppColors.lineBlue,
      onBack: onBack,
      onNext: onContinue,
    );
  }
}

/// Layout shell that centers reference content between the fixed header/footer.
class AssessmentShell extends StatelessWidget {
  const AssessmentShell({
    super.key,
    required this.title,
    required this.filledSteps,
    required this.ctaLabel,
    required this.ctaEnabled,
    required this.ctaColor,
    required this.onBack,
    this.onContinue,
    this.showFooter = true,
    this.centerBody = true,
    required this.child,
  });

  final String title;
  final int filledSteps;
  final String ctaLabel;
  final bool ctaEnabled;
  final Color ctaColor;
  final VoidCallback onBack;
  final VoidCallback? onContinue;
  final bool showFooter;
  final bool centerBody;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double viewInsetsBottom = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: AppColors.canvasBackground,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AssessmentHeader(
            title: title,
            filledSteps: filledSteps,
            onBack: onBack,
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                const double verticalPadding = 20;
                final double minHeight = math.max(
                  0,
                  constraints.maxHeight -
                      (verticalPadding * 2) -
                      viewInsetsBottom,
                );
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    20,
                    verticalPadding,
                    20,
                    verticalPadding + viewInsetsBottom,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: minHeight),
                    child: Align(
                      alignment: centerBody && viewInsetsBottom == 0
                          ? Alignment.center
                          : Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 350),
                        child: child,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (showFooter)
            AssessmentFooter(
              ctaLabel: ctaLabel,
              ctaEnabled: ctaEnabled,
              ctaColor: ctaColor,
              onBack: onBack,
              onContinue: onContinue,
            ),
        ],
      ),
    );
  }
}
