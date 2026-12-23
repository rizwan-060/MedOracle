import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../providers/assessment_session_provider.dart';
import '../widgets/assessment_actions.dart';
import '../widgets/assessment_header.dart';
import '../widgets/doctor_to_see_band.dart';
import '../widgets/main_finding_card.dart';
import '../widgets/stacked_reports_card.dart';

/// Descriptive alias for [AssessmentMainFindingScreen].
typedef AssessmentPrimaryFindingScreen = AssessmentMainFindingScreen;

/// Screen 6A — Main Finding.
///
/// First assessment output shown after the intake wizard is submitted
/// (design: v8 Step 6A "Stacked reports, heart on top"). The primary action
/// is handed in by the router and advances to the risk trajectory screen.
class AssessmentMainFindingScreen extends ConsumerWidget {
  const AssessmentMainFindingScreen({
    super.key,
    this.onTrajectoryAction,
    this.onReasoningAction,
    this.onClose,
  });

  /// Routes forward to the risk trajectory screen (wired by the router).
  final VoidCallback? onTrajectoryAction;

  /// Routes to the explainable-AI screen, "How our AI reached this result"
  /// (wired by the router).
  final VoidCallback? onReasoningAction;

  /// Leaves the results flow back to Step 5 (wired by the router).
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(assessmentSessionProvider);
    final auth = ref.watch(authControllerProvider);
    final bool hasLive = session.hasLiveAssessment;

    final double? cardioPct = session.cardiovascularRiskPercent;
    final double? diabetesPct = session.diabetesRiskPercent;
    final double? confidencePct = session.consensusConfidencePercent;
    final String? liveSummary = session.clinicalSummary;
    final String conditionTitle =
        session.primaryConditionTitle ?? 'Coronary Artery Disease Risk';
    final String urgencyLabel = session.urgencyDisplayLabel ?? 'High Urgency';
    final String specialty = session.recommendedSpecialty ?? 'Cardiology';

    final String cardioScoreText = cardioPct != null
        ? 'About ${cardioPct.round()} in 100'
        : 'About 24 in 100';
    final String cardioRiskTier = cardioPct == null
        ? 'High risk'
        : (cardioPct >= 20
            ? 'High risk'
            : (cardioPct >= 10 ? 'Moderate risk' : 'Low risk'));
    final String diabetesRiskTier = diabetesPct == null
        ? 'Not assessed'
        : (diabetesPct >= 20
            ? 'High risk'
            : (diabetesPct >= 10 ? 'Moderate risk' : 'Low risk'));
    final String basedOn = session.reasoningFacts.isNotEmpty
        ? session.reasoningFacts.map((f) => f.label).join(', ')
        : 'your submitted health profile, symptoms, and labs';

    return Scaffold(
      backgroundColor: AppColors.canvasBackground,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              AppColors.dustyTaupe.withValues(alpha: 0.30),
              AppColors.canvasBackground,
              AppColors.canvasBackground,
            ],
            stops: const <double>[0.0, 0.45, 1.0],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AssessmentHeader(onClose: onClose),
              Expanded(
                child: (auth.isAuthenticated && !hasLive)
                    ? Padding(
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
                                'No assessment result yet',
                                style: AppTextStyles.instrumentSerif(
                                  fontSize: 24.0,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.headerText,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Complete and submit an assessment to see your primary finding and AI consensus.',
                                style: AppTextStyles.lexend(
                                  fontSize: 14.0,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            MainFindingCard(
                              onReasoningTap: onReasoningAction,
                              condition: conditionTitle,
                              confidence: confidencePct ?? 88.5,
                              urgencyLabel: urgencyLabel,
                              summary: liveSummary ??
                                  'Your reported chest pain on exertion, blood pressure history and '
                                      'cholesterol results together point to an elevated risk of heart '
                                      'disease. We recommend an in-person check-up with a specialist soon.',
                            ),
                            DoctorToSeeBand(specialty: specialty),
                            hasLive
                                ? StackedReportsCard(
                                    primaryReportName: conditionTitle,
                                    primaryReportRisk: cardioRiskTier,
                                    primaryScoreText: cardioScoreText,
                                    basedOnText: basedOn,
                                    formulaName:
                                        'Multi-Agent Consensus & Clinical Models',
                                    nextReportName: 'Type 2 diabetes',
                                    nextReportRisk: diabetesRiskTier,
                                  )
                                : const StackedReportsCard(),
                          ],
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    AssessmentPrimaryAction(
                      label: 'View risk trajectory',
                      onTap: onTrajectoryAction,
                    ),
                    const SizedBox(height: 16),
                    AssessmentDonePill(
                      label: 'Done',
                      onTap: onClose,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
