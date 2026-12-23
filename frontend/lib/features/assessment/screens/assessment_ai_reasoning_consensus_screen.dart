import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text_styles.dart';
import 'package:medoracle/core/widgets/assessment_section_card.dart';
import 'package:medoracle/core/widgets/disclaimer_text.dart';
import 'package:medoracle/core/widgets/glass_pill_button.dart';
import 'package:medoracle/core/widgets/gradient_cta_button.dart';
import '../models/assessment_data.dart';
import '../providers/assessment_session_provider.dart';
import '../widgets/doubt_warning_card.dart';
import '../widgets/reasoning_map_chart.dart';
import '../widgets/specialist_check_stack.dart';
import '../widgets/assessment_header.dart';

/// Clean alias for [FirstAssessmentScreen] explicitly naming its role.
typedef AssessmentReasoningScreen = FirstAssessmentScreen;
typedef AssessmentAiReasoningConsensusScreen = FirstAssessmentScreen;

/// Explainable AI & Multi-Agent Consensus Screen.
///
/// Explains *how* the result was reached: the reasoning map, the specialist
/// checks, and the debate/contradictions resolved before reaching consensus.
class FirstAssessmentScreen extends ConsumerStatefulWidget {
  const FirstAssessmentScreen({
    super.key,
    this.onPrimaryAction,
    this.onSecondaryAction,
    this.onClose,
    this.confidence,
    this.facts,
    this.models,
    this.checks,
    this.resultTitle,
    this.resultConfidence,
    this.doubtMessage,
    this.ruledOutMessage,
    this.ruledOutHighlights,
  });

  /// Wired to the primary button - route forward to the risk trajectory
  /// screen (`RouteNames.resultsTrajectory`).
  final VoidCallback? onPrimaryAction;

  /// Wired to the secondary button - go back to the results
  /// (`RouteNames.resultsReports`).
  final VoidCallback? onSecondaryAction;

  /// Wired to the close button (`RouteNames.resultsReports`).
  final VoidCallback? onClose;

  /// Optional explicit override for confidence (used by standalone widget tests).
  final String? confidence;
  final List<ReasoningFact>? facts;
  final List<ReasoningModel>? models;
  final List<SpecialistCheck>? checks;
  final String? resultTitle;
  final String? resultConfidence;
  final String? doubtMessage;
  final String? ruledOutMessage;
  final List<String>? ruledOutHighlights;

  @override
  ConsumerState<FirstAssessmentScreen> createState() =>
      _FirstAssessmentScreenState();
}

class _FirstAssessmentScreenState
    extends ConsumerState<FirstAssessmentScreen> {
  int _selectedCheck = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(assessmentSessionProvider.notifier)
          .fetchReasoningGraphIfMissing();
    });
  }

  void _placeholder(BuildContext context, String destination) {
    debugPrint(
      '[MedOracle] TODO: route to "$destination" from FirstAssessmentScreen.',
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('TODO: route to $destination')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(assessmentSessionProvider);
    final auth = ref.watch(authControllerProvider);
    final bool hasLive = session.hasLiveAssessment;

    final bool hasExplicitOverrides = widget.confidence != null ||
        widget.facts != null ||
        widget.models != null ||
        widget.checks != null;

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
                  onClose:
                      widget.onClose ?? () => _placeholder(context, 'close'),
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
                          'No consensus reasoning yet',
                          style: AppTextStyles.instrumentSerif(
                            fontSize: 24.0,
                            fontWeight: FontWeight.w600,
                            color: AppColors.headerText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Submit an assessment first to inspect specialist checks, AI debate, and the reasoning map.',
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

    final String rawConfidence = widget.confidence ??
        (hasLive && session.consensusConfidencePercent != null
            ? session.consensusConfidencePercent!.toStringAsFixed(1)
            : '88.5');
    final String cleanConfidence =
        rawConfidence.replaceAll('%', '').trim();

    final List<ReasoningFact> facts = widget.facts ??
        (hasLive ? session.reasoningFacts : AssessmentDemoData.facts);
    final List<ReasoningModel> models = widget.models ??
        (hasLive ? session.reasoningModels : AssessmentDemoData.models);
    final List<SpecialistCheck> checks = widget.checks ??
        (hasLive ? session.specialistChecks : AssessmentDemoData.checks);

    final String resultTitle = widget.resultTitle ??
        (hasLive
            ? (session.primaryConditionTitle ?? 'Clinical Risk Assessment')
            : AssessmentDemoData.resultTitle);
    final String resultConfidence =
        widget.resultConfidence ?? '$cleanConfidence% sure';

    final liveDebate = hasLive ? session.debateInsight : null;
    final String doubtMessage = widget.doubtMessage ??
        liveDebate?.doubtMessage ??
        'Could this just be muscle strain, since it only started 4 days ago?';
    final String ruledOutMessage = widget.ruledOutMessage ??
        liveDebate?.ruledOutMessage ??
        'Pain spreading to the jaw during walking, combined with these, points to the heart:';
    final List<String> ruledOutHighlights = widget.ruledOutHighlights ??
        liveDebate?.highlights ??
        (hasLive
            ? const <String>[]
            : const <String>['Cholesterol 242', 'BP 146', 'Family history']);

    final String badge = checks.isEmpty
        ? 'Reviewed'
        : checks[_selectedCheck.clamp(0, checks.length - 1)].badge;
    final int checkCount = checks.length;
    final String checksHeading = checkCount > 0
        ? 'The $checkCount specialist check${checkCount == 1 ? '' : 's'}'
        : 'Specialist checks';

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
                      widget.onClose ?? () => _placeholder(context, 'close'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const SizedBox(height: 18),
                      const Text(
                        'HOW OUR AI REACHED THIS RESULT',
                        style: AppTextStyles.eyebrow,
                      ),
                      const SizedBox(height: 8),
                      Text.rich(
                        TextSpan(
                          children: <InlineSpan>[
                            const TextSpan(text: 'Why we are '),
                            TextSpan(
                              text: '$cleanConfidence% sure',
                              style: AppTextStyles.resultsHeadlineAccent,
                            ),
                          ],
                        ),
                        style: AppTextStyles.resultsHeadline,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        checkCount > 0
                            ? '$checkCount specialist AI check${checkCount == 1 ? '' : 's'} reviewed your details separately and reached consensus.'
                            : 'Specialist AI checks reviewed your details separately.',
                        style: AppTextStyles.resultsBody,
                      ),
                      const SizedBox(height: 22),
                      AssessmentSectionCard(
                        stepNumber: '1',
                        title: 'Visual reasoning map',
                        subtitle: 'How your details became the result',
                        child: ReasoningMapChart(
                          facts: facts,
                          models: models,
                          resultTitle: resultTitle,
                          resultConfidence: resultConfidence,
                        ),
                      ),
                      const SizedBox(height: 20),
                      AssessmentSectionCard(
                        stepNumber: '2',
                        title: checksHeading,
                        subtitle: 'Tap the paper behind to read the next one',
                        emphasized: true,
                        trailing: _HeaderPill(label: badge),
                        child: SpecialistCheckStack(
                          checks: checks,
                          onIndexChanged: (int index) =>
                              setState(() => _selectedCheck = index),
                        ),
                      ),
                      const SizedBox(height: 20),
                      AssessmentSectionCard(
                        stepNumber: '3',
                        title: 'What our AI debated',
                        subtitle: 'We challenged the result before agreeing',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            DoubtRaisedCard(message: doubtMessage),
                            const VerticalFlowArrow(),
                            RuledOutCard(
                              message: ruledOutMessage,
                              highlights: ruledOutHighlights,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      const DisclaimerText(),
                      const SizedBox(height: 16),
                      GradientCtaButton(
                        label: 'View risk trajectory',
                        onPressed: widget.onPrimaryAction ??
                            () => _placeholder(context, 'risk trajectory'),
                      ),
                      const SizedBox(height: 10),
                      GlassPillButton.footer(
                        label: 'Back to results',
                        onTap: widget.onSecondaryAction ??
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

/// Small pill rendered in the header of the highlighted section.
class _HeaderPill extends StatelessWidget {
  const _HeaderPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.cardSurface.withValues(alpha: 0.60),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.borderSubtle, width: 1.5),
      ),
      child: Text(
        label,
        style: AppTextStyles.chipLabel.copyWith(
          fontWeight: FontWeight.w800,
          color: AppColors.refPlum,
        ),
      ),
    );
  }
}