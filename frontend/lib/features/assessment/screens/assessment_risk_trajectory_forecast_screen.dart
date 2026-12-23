import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text_styles.dart';
import 'package:medoracle/core/widgets/disclaimer_text.dart';
import 'package:medoracle/core/widgets/glass_pill_button.dart';
import '../models/assessment_data.dart';
import '../providers/assessment_session_provider.dart';
import '../widgets/risk_action_card.dart';
import '../widgets/risk_reduction_bar.dart';
import '../widgets/risk_trajectory_dial.dart';

// Added import for the AssessmentHeader
import '../widgets/assessment_header.dart';

/// Descriptive alias for [RiskTrajectoryScreen].
typedef AssessmentRiskTrajectoryForecastScreen = RiskTrajectoryScreen;

/// Risk trajectory screen of the intake flow.
///
/// Shows where the risk sits today, where it is heading and which behaviour
/// changes move it back down.
class RiskTrajectoryScreen extends ConsumerWidget {
  const RiskTrajectoryScreen({
    super.key,
    this.onPrimaryAction,
    this.onSecondaryAction,
    this.onClose,
    this.levelLabel,
    this.levelCaption = 'your risk level today',
    this.todayValue,
    this.projectedValue,
    this.actions,
  });

  /// Optional action hook.
  final VoidCallback? onPrimaryAction;

  /// Wired to the return button - go back to the results
  /// (`RouteNames.resultsReports`).
  final VoidCallback? onSecondaryAction;

  /// Wired to the close button (`RouteNames.resultsReports`).
  final VoidCallback? onClose;

  /// Current risk level shown in the middle of the gauge.
  final String? levelLabel;

  /// Caption below the current risk level.
  final String levelCaption;

  /// Risk per 100 people today.
  final String? todayValue;

  /// Risk per 100 people in one year if nothing changes.
  final String? projectedValue;

  /// Behaviour changes ordered by how much they help.
  final List<RiskReductionAction>? actions;

  void _placeholder(BuildContext context, String destination) {
    debugPrint(
      '[MedOracle] TODO: route to "$destination" from RiskTrajectoryScreen.',
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('TODO: route to $destination')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(assessmentSessionProvider);
    final auth = ref.watch(authControllerProvider);
    final bool hasLive = session.hasLiveAssessment;
    final bool hasExplicitOverrides = levelLabel != null ||
        todayValue != null ||
        projectedValue != null ||
        actions != null;

    if (auth.isAuthenticated && !hasLive && !hasExplicitOverrides) {
      return Scaffold(
        backgroundColor: AppColors.refCanvasBottom,
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: AppColors.canvasGradient),
          child: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AssessmentHeader(
                  onClose: onClose ?? () => _placeholder(context, 'close'),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurface,
                      borderRadius: BorderRadius.circular(12.0),
                      border: Border.all(
                        color: AppColors.borderSubtle,
                        width: 1.5,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          'No risk trajectory yet',
                          style: AppTextStyles.instrumentSerif(
                            fontSize: 24.0,
                            fontWeight: FontWeight.w600,
                            color: AppColors.headerText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Complete an assessment first to see your 12-month risk projection and lifestyle impact.',
                          style: AppTextStyles.resultsBody,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final traj = session.trajectorySummary;
    final String effectiveLevel =
        levelLabel ?? (hasLive ? traj.levelLabel : 'High');
    final String effectiveToday = todayValue ??
        (hasLive ? (traj.today?.toString() ?? '--') : '24');
    final String effectiveProjected = projectedValue ??
        (hasLive ? (traj.projected?.toString() ?? effectiveToday) : '29');
    final List<RiskReductionAction> effectiveActions = actions ??
        (hasLive ? session.trajectoryActions : AssessmentDemoData.actions);
    final String headline = hasLive
        ? (traj.direction.contains('increas') || traj.direction.contains('worsen')
            ? 'Your heart risk is rising'
            : (traj.direction.contains('improv') || traj.direction.contains('decreas')
                ? 'Your heart risk is improving'
                : 'Your projected 12-month risk'))
        : 'Your heart risk is rising';

    return Scaffold(
      backgroundColor: AppColors.refCanvasBottom,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.canvasGradient),
        child: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AssessmentHeader(
                  onClose:
                      onClose ?? () => _placeholder(context, 'close'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const SizedBox(height: 18),
                      const Text(
                        'NEXT 12 MONTHS',
                        style: AppTextStyles.eyebrow,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        headline,
                        style: AppTextStyles.resultsHeadline,
                      ),
                      const SizedBox(height: 16),
                      RiskTrajectoryDial(
                        levelLabel: effectiveLevel,
                        levelCaption: levelCaption,
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'People like you who have a heart attack or stroke within '
                        '10 years',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.metricLabel,
                      ),
                      const SizedBox(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Expanded(
                            child: _RiskMetric(
                              value: effectiveToday,
                              label: 'out of 100',
                              caption: 'today',
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 44,
                            color: AppColors.borderSubtle,
                          ),
                          Expanded(
                            child: _RiskMetric(
                              value: effectiveProjected,
                              label: 'out of 100',
                              caption: 'in 1 year, if nothing changes',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      const Text(
                        'WHAT HELPS MOST',
                        style: AppTextStyles.eyebrow,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Your $effectiveProjected out of 100 goes down when you '
                        'make these changes',
                        style: AppTextStyles.metricLabel,
                      ),
                      const SizedBox(height: 12),
                      if (effectiveActions.isNotEmpty)
                        RiskActionCard(action: effectiveActions.first)
                      else
                        Text(
                          'Run a lifestyle simulation from the dashboard to explore how habit changes affect your projected risk.',
                          style: AppTextStyles.resultsBody,
                        ),
                      if (effectiveActions.length > 1) ...<Widget>[
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            for (int index = 1;
                                index < effectiveActions.length;
                                index++)
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    right: index == effectiveActions.length - 1
                                        ? 0
                                        : 10,
                                  ),
                                  child: RiskActionCard(
                                    action: effectiveActions[index],
                                    compact: true,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      const RiskReductionLegend(
                        affectedLabel: 'still affected',
                        improvementLabel: 'fewer than if nothing changes',
                      ),
                      const SizedBox(height: 14),
                      const DisclaimerText(),
                      const SizedBox(height: 20),
                      GlassPillButton.footer(
                        label: 'Back to results',
                        onTap: onSecondaryAction ??
                            () => _placeholder(context, 'results'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One of the two headline risk numbers.
class _RiskMetric extends StatelessWidget {
  const _RiskMetric({
    required this.value,
    required this.label,
    required this.caption,
  });

  final String value;
  final String label;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Text(value, style: AppTextStyles.metricValue),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.metricLabel,
              ),
            ),
          ],
        ),
        Text(caption, style: AppTextStyles.metricLabel),
      ],
    );
  }
}