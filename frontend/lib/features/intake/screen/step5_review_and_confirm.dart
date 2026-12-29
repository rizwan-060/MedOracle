import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../assessment/providers/assessment_session_provider.dart';
import '../providers/as5_review_provider.dart';
import '../widgets/assessment_chrome.dart';
import '../widgets/review_card_contents.dart';
import '../widgets/review_deck.dart';

/// AS5 — swipeable review deck with four summary cards and final submission.
class ReviewAndConfirmScreen extends ConsumerStatefulWidget {
  const ReviewAndConfirmScreen({super.key});

  static const String routePath = RouteNames.step5Review;

  @override
  ConsumerState<ReviewAndConfirmScreen> createState() =>
      _ReviewAndConfirmScreenState();
}

class _ReviewAndConfirmScreenState extends ConsumerState<ReviewAndConfirmScreen> {
  Future<void> _submit(
    As5ReviewController controller,
    As5ReviewState state,
  ) async {
    final sessionState = ref.read(assessmentSessionProvider);
    if (state.submitted || sessionState.isSubmitting) return;
    final ok = await ref
        .read(assessmentSessionProvider.notifier)
        .submitFullIntakeAndAssess();
    if (!mounted || !context.mounted) return;
    if (!ok) {
      final err = ref.read(assessmentSessionProvider).error ??
          'Assessment submission failed.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    context.go(RouteNames.resultsReports);
  }

  List<ReviewDeckData> _cards(As5ReviewController controller) {
    return <ReviewDeckData>[
      ReviewDeckData(
        title: '1. Symptoms',
        subtitle: 'From Step 3 what you reported',
        tabLabel: '1. Symptoms',
        body: const ReviewSymptomsCardBody(),
        onEdit: () => context.go(RouteNames.step3Symptoms),
      ),
      ReviewDeckData(
        title: '2. Clinical Status & History',
        subtitle: 'From Steps 2A and 2B',
        tabLabel: 'Next 2. Clinical Status & History',
        body: const ReviewClinicalCardBody(),
        onEdit: () => context.go(RouteNames.step2b),
      ),
      ReviewDeckData(
        title: '3. Labs & Vitals',
        subtitle: 'From Step 4 vitals and blood tests',
        tabLabel: '3. Labs & Vitals',
        body: const ReviewLabsCardBody(),
        onEdit: () => context.go(RouteNames.step4Labs),
      ),
      ReviewDeckData(
        title: '4. Lab Record Details',
        subtitle: 'From Step 4 test and report',
        tabLabel: '4. Lab Record Details',
        body: const ReviewLabRecordCardBody(),
        onEdit: () => context.go(RouteNames.step4Labs),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final As5ReviewState state = ref.watch(as5ReviewProvider);
    final As5ReviewController controller = ref.read(as5ReviewProvider.notifier);
    final bool isSubmitting = ref.watch(
      assessmentSessionProvider.select((s) => s.isSubmitting),
    );

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: AppColors.canvasBackground,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AssessmentHeader(
            title: 'Review your data',
            filledSteps: 5,
            onBack: () => context.go(RouteNames.step4Labs),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const SizedBox(height: 22),
                  Center(
                    child: Container(
                      width: 64,
                      height: 20,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[
                            AppColors.bookmarkRedLight,
                            AppColors.bookmarkRedMid,
                            AppColors.bookmarkRedDark,
                          ],
                        ),
                      ),
                      child: Center(
                        child: Container(
                          width: 48,
                          height: 4,
                          color: AppColors.cardSurface.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ReviewDeck(
                    cards: _cards(controller),
                    index: state.index,
                    onNext: controller.next,
                    onPrevious: controller.previous,
                  ),
                  const SizedBox(height: 40),
                  ReviewDeckControls(
                    index: state.index,
                    count: As5ReviewState.cardCount,
                    onPrevious: controller.previous,
                    onNext: controller.next,
                    onDotTap: controller.goTo,
                  ),
                ],
              ),
            ),
          ),
          AssessmentFooter(
            ctaLabel: isSubmitting
                ? 'Analyzing...'
                : (state.submitted ? '✓ Submitted' : 'Submit Assessment'),
            ctaEnabled: !isSubmitting,
            ctaColor: state.submitted
                ? AppColors.submittedGreen
                : AppColors.terracottaAccent,
            onBack: () => context.go(RouteNames.step4Labs),
            onContinue: () => _submit(controller, state),
            topBorderColor: AppColors.headerText.withValues(alpha: 0.15),
            backBorderColor: AppColors.headerText.withValues(alpha: 0.40),
          ),
        ],
      ),
    );
  }
}
