import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/pill_button.dart';
import '../providers/assessment_session_provider.dart';
import '../widgets/rs1_reports_desk.dart';
import '../widgets/rs1_top_panels.dart';

/// Descriptive alias for [AssessmentMainFindingScreen].
typedef AssessmentPrimaryFindingScreen = AssessmentMainFindingScreen;

/// RS1 — Full Report ("Your results").
///
/// Matches `design_refs/RS1_FullReport.dc.html` & `medoracle-results/SKILL.md`:
/// shared 207px header, interactive coat reveal + confidence ring, MAIN FINDING
/// section, Multiple Reports counter desk, and scroll-end CTA to RS2 (no fixed
/// footer). Preserves live Riverpod `assessmentSessionProvider` & auth wiring.
class AssessmentMainFindingScreen extends ConsumerStatefulWidget {
  const AssessmentMainFindingScreen({
    super.key,
    this.onTrajectoryAction,
    this.onReasoningAction,
    this.onCareFinderAction,
    this.onClose,
  });

  /// Scroll-end CTA -> RS2 (`RouteNames.resultsTrajectory`).
  final VoidCallback? onTrajectoryAction;

  /// Explainable AI reasoning link -> RS4 (`RouteNames.resultsReasoning`).
  final VoidCallback? onReasoningAction;

  /// Specialist booking button -> RS3 (`RouteNames.resultsCareFinder`).
  final VoidCallback? onCareFinderAction;

  /// Header back action (`RouteNames.step5Review` / pop).
  final VoidCallback? onClose;

  @override
  ConsumerState<AssessmentMainFindingScreen> createState() =>
      _AssessmentMainFindingScreenState();
}

class _AssessmentMainFindingScreenState
    extends ConsumerState<AssessmentMainFindingScreen> {
  bool _coatOpen = false;
  bool _sureOpen = false;

  void _handleBack(BuildContext context) {
    final VoidCallback? closeCb = widget.onClose;
    if (closeCb != null) {
      closeCb();
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.step5Review);
    }
  }

  String _cleanPercent(double? raw) {
    if (raw == null) return '88.5';
    final double clamped = raw.clamp(0.0, 100.0);
    return clamped % 1 == 0
        ? clamped.toInt().toString()
        : clamped.toStringAsFixed(1);
  }

  List<Rs1SpecialistReport> _buildReports({
    required bool hasLive,
    required String conditionTitle,
    required double? cardioPct,
    required double? diabetesPct,
    required String basedOn,
    required String clinicalSummary,
  }) {
    if (!hasLive) {
      return const <Rs1SpecialistReport>[
        Rs1SpecialistReport(
          department: 'Cardiology',
          tint: AppColors.pastelMist,
          checked:
              'Your chest pain, blood pressure and cholesterol, taken together.',
          takeaway:
              'About 24 in 100 people like you may have a heart attack or stroke within 10 years.',
          nextStep:
              'See a cardiologist for an in-person check-up and a heart tracing (ECG).',
        ),
        Rs1SpecialistReport(
          department: 'Endocrinology',
          tint: AppColors.pastelSage,
          checked:
              'Your waist size, weight, activity level and eating habits.',
          takeaway:
              'Your chance of type 2 diabetes in the next 10 years is moderate, about 17 in 100.',
          nextStep:
              'Ask for a simple fasting blood sugar test at your check-up.',
        ),
        Rs1SpecialistReport(
          department: 'Pathology',
          tint: AppColors.pastelButter,
          checked: 'Your cholesterol results: total 242 and HDL 37.',
          takeaway:
              'Your cholesterol is above the healthy range and your "good" HDL cholesterol is low.',
          nextStep:
              'Repeat a fasting cholesterol test in 6 to 8 weeks after changing your diet.',
        ),
        Rs1SpecialistReport(
          department: 'General Medicine',
          tint: AppColors.pastelBlush,
          checked:
              'Your smoking, blood pressure of 146 and overall daily habits.',
          takeaway:
              'Quitting smoking and lowering blood pressure would help your heart the most.',
          nextStep:
              'Ask about stop-smoking support and start a home blood pressure log.',
        ),
      ];
    }

    final int cardioDisplay = cardioPct?.round() ?? 20;
    final int diabetesDisplay = diabetesPct?.round() ?? 15;
    return <Rs1SpecialistReport>[
      Rs1SpecialistReport(
        department: 'Cardiology',
        tint: AppColors.pastelMist,
        checked: 'Reviewed $basedOn for cardiovascular patterns.',
        takeaway:
            '$conditionTitle · about $cardioDisplay in 100 10-year cardiovascular risk estimate.',
        nextStep:
            'Share these numbers with your specialist at an in-person check-up.',
      ),
      Rs1SpecialistReport(
        department: 'Endocrinology',
        tint: AppColors.pastelSage,
        checked: 'Evaluated metabolic and glycemic risk markers.',
        takeaway: diabetesPct != null
            ? 'Estimated type 2 diabetes risk is about $diabetesDisplay in 100.'
            : 'Metabolic profile reviewed alongside your primary finding.',
        nextStep: 'Confirm fasting glucose and HbA1c trends with your clinician.',
      ),
      Rs1SpecialistReport(
        department: 'Pathology',
        tint: AppColors.pastelButter,
        checked: 'Lab biomarkers and vital signs included in your submission.',
        takeaway: clinicalSummary,
        nextStep: 'Follow up with repeat lab testing as advised by your doctor.',
      ),
      Rs1SpecialistReport(
        department: 'General Medicine',
        tint: AppColors.pastelBlush,
        checked: 'Overall lifestyle, sleep, and medical history inputs.',
        takeaway:
            'Targeted habit changes can steadily lower your 12-month risk trajectory.',
        nextStep:
            'Explore your 12-month what-if plan below to pick manageable steps.',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(assessmentSessionProvider);
    final auth = ref.watch(authControllerProvider);
    final bool hasLive = session.hasLiveAssessment;

    final Widget header = AppHeader(
      title: 'Your results',
      subtitle: 'Here is what we found from your details.',
      onBack: () => _handleBack(context),
    );

    if (auth.isAuthenticated && !hasLive) {
      return Scaffold(
        backgroundColor: AppColors.cream,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            header,
            Padding(
              padding: const EdgeInsets.all(20),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.line, width: 1.5),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'No assessment result yet',
                      style: AppText.newsreader(
                        size: 24,
                        weight: FontWeight.w700,
                        color: AppColors.slate,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Complete and submit an assessment to see your primary finding and AI consensus.',
                      style: AppText.body(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final double? confidencePct = session.consensusConfidencePercent;
    final String confidenceText = _cleanPercent(confidencePct);
    final double confidenceFraction =
        ((confidencePct ?? 88.5) / 100.0).clamp(0.0, 1.0);

    final String conditionTitle =
        session.primaryConditionTitle ?? 'Coronary Artery Disease Risk';
    final String summaryText = session.clinicalSummary ??
        'Your reported chest pain on exertion, blood pressure history and '
            'cholesterol results together point to an elevated risk of heart '
            'disease. We recommend an in-person check-up with a specialist soon.';
    final String specialty = session.recommendedSpecialty ?? 'Cardiology';
    final String basedOn = session.reasoningFacts.isNotEmpty
        ? session.reasoningFacts.map((f) => f.label).join(', ')
        : 'your submitted health profile, symptoms, and labs';

    final String primaryHeading = specialty.toLowerCase().contains('cardio')
        ? 'Cardiologist \u00B7 start here'
        : '$specialty \u00B7 start here';
    final String secondaryHeading = specialty.toLowerCase().contains('endocrin')
        ? 'Cardiologist \u00B7 later'
        : 'Endocrinologist \u00B7 later';

    final Rs1SpecialistNote primaryNote = Rs1SpecialistNote(
      heading: primaryHeading,
      isPrimary: true,
      reason: hasLive
          ? 'Matched from $basedOn and your consensus finding.'
          : 'Matched because of your chest pain on exertion, blood pressure of 146 and cholesterol of 242.',
      timing: 'Best seen within the next 1\u20132 weeks',
    );
    final Rs1SpecialistNote secondaryNote = Rs1SpecialistNote(
      heading: secondaryHeading,
      reason: hasLive
          ? 'Follow up on metabolic markers alongside your primary assessment.'
          : 'Matched because your type 2 diabetes risk is moderate. Not urgent, worth raising at your check-up.',
    );
    final String bookLabel = specialty.toLowerCase().contains('cardio')
        ? 'Book a cardiology visit'
        : 'Book ${specialty.toLowerCase()} visit';

    final List<Rs1SpecialistReport> reports = _buildReports(
      hasLive: hasLive,
      conditionTitle: conditionTitle,
      cardioPct: session.cardiovascularRiskPercent,
      diabetesPct: session.diabetesRiskPercent,
      basedOn: basedOn,
      clinicalSummary: summaryText,
    );

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          header,
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Rs1TopRowSection(
                    confidenceText: confidenceText,
                    confidenceFraction: confidenceFraction,
                    coatOpen: _coatOpen,
                    sureOpen: _sureOpen,
                    onToggleCoat: () => setState(() => _coatOpen = !_coatOpen),
                    onToggleSure: () => setState(() => _sureOpen = !_sureOpen),
                    primaryNote: primaryNote,
                    secondaryNote: secondaryNote,
                    bringWithYou: hasLive
                        ? basedOn
                        : 'your blood pressure and cholesterol numbers.',
                    bookLabel: bookLabel,
                    onBookVisit: widget.onCareFinderAction ??
                        () => context.push(RouteNames.resultsCareFinder),
                    onInspectReasoning: widget.onReasoningAction ??
                        () => context.push(RouteNames.resultsReasoning),
                  ),
                  const SizedBox(height: 36),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.pastelBlush,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'MAIN FINDING',
                        style: AppText.lexend(
                          size: 13,
                          weight: FontWeight.w700,
                          spacing: 1.3,
                          color: AppColors.ink,
                          height: 16 / 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    conditionTitle,
                    style: AppText.newsreader(
                      size: 34,
                      weight: FontWeight.w700,
                      color: AppColors.ink,
                      height: 40 / 34,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    summaryText,
                    style: AppText.lexend(
                      size: 16,
                      height: 25 / 16,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 36),
                  Rs1ReportsDesk(reports: reports),
                  const SizedBox(height: 36),
                  PillButton(
                    label: 'See how my risk could change',
                    onPressed: widget.onTrajectoryAction ??
                        () => context.push(RouteNames.resultsTrajectory),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
