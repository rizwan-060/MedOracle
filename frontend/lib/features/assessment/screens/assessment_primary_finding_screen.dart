import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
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
    final cardioPct = session.cardiovascularRiskPercent;
    final liveSummary = session.clinicalSummary;
    final String urgencyLabel = cardioPct == null
        ? 'High Urgency'
        : (cardioPct >= 20
            ? 'High Urgency'
            : (cardioPct >= 10 ? 'Moderate Urgency' : 'Low Urgency'));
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
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      MainFindingCard(
                        onReasoningTap: onReasoningAction,
                        confidence: cardioPct ?? 88.5,
                        urgencyLabel: urgencyLabel,
                        summary: liveSummary ??
                            'Your reported chest pain on exertion, blood pressure history and '
                                'cholesterol results together point to an elevated risk of heart '
                                'disease. We recommend an in-person check-up with a specialist soon.',
                      ),
                      DoctorToSeeBand(),
                      StackedReportsCard(),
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
