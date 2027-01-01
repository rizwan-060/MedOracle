import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../simulation/models/simulation_models.dart';
import '../../simulation/providers/simulation_providers.dart';
import '../providers/assessment_session_provider.dart';

/// RS2 — Combined 12-Month Health Trajectory & Interactive What-If Planner.
///
/// Merges the trajectory projection and counterfactual lifestyle simulator
/// into a single screen matching `design_refs/RS2_TrajectoryWhatIf.dc.html`.
class Rs2TrajectoryWhatIfScreen extends ConsumerWidget {
  const Rs2TrajectoryWhatIfScreen({
    super.key,
    this.onClose,
    this.onSaved,
  });

  /// Invoked when the header back button is tapped.
  final VoidCallback? onClose;

  /// Invoked after "Save my plan" finishes saving.
  final VoidCallback? onSaved;

  static const List<_Rs2HabitDef> _habits = <_Rs2HabitDef>[
    _Rs2HabitDef(
      key: 'q',
      switchTitle: 'Quit smoking',
      planTitle: 'Quit smoking',
      switchHint: 'Helps a lot',
      planHint: 'helps a lot',
    ),
    _Rs2HabitDef(
      key: 'b',
      switchTitle: 'Blood pressure',
      planTitle: 'Lower blood pressure',
      switchHint: 'Helps well',
      planHint: 'helps well',
    ),
    _Rs2HabitDef(
      key: 'w',
      switchTitle: 'Lose weight',
      planTitle: 'Lose weight',
      switchHint: 'Helps some',
      planHint: 'helps some',
    ),
    _Rs2HabitDef(
      key: 'k',
      switchTitle: 'Walk daily',
      planTitle: 'Walk 30 minutes a day',
      switchHint: 'Helps some',
      planHint: 'helps some',
    ),
    _Rs2HabitDef(
      key: 'e',
      switchTitle: 'Eat healthier',
      planTitle: 'Eat healthier',
      switchHint: 'Helps a little',
      planHint: 'helps a little',
      fullWidth: true,
    ),
  ];

  void _handleBack(BuildContext context) {
    final VoidCallback? closeCb = onClose;
    if (closeCb != null) {
      closeCb();
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.resultsReports);
    }
  }

  Future<void> _savePlan(BuildContext context, WidgetRef ref) async {
    await ref
        .read(counterfactualSimulationProvider.notifier)
        .simulateWithBackend();
    if (!context.mounted) return;

    final simState = ref.read(counterfactualSimulationProvider);
    if (simState.error != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(simState.error!)));
    }

    ref.read(savedActionPlanProvider.notifier).save(
          SavedActionPlan(
            inputs: ref.read(lifestyleInputsProvider),
            projection: ref.read(riskProjectionProvider),
          ),
        );

    final VoidCallback? savedCb = onSaved;
    if (savedCb != null) {
      savedCb();
      return;
    }
    context.go(RouteNames.dashboard);
  }

  static _RiskTier _tierFor(int score) {
    if (score < 10) return _RiskTier.low;
    if (score < 20) return _RiskTier.moderate;
    return _RiskTier.high;
  }

  static String _tierLabel(_RiskTier tier) {
    switch (tier) {
      case _RiskTier.low:
        return 'Low';
      case _RiskTier.moderate:
        return 'Moderate';
      case _RiskTier.high:
        return 'High';
    }
  }

  static Color _tierColor(_RiskTier tier) {
    switch (tier) {
      case _RiskTier.low:
        return AppColors.submittedGreen;
      case _RiskTier.moderate:
        return AppColors.rs2Amber;
      case _RiskTier.high:
        return AppColors.terracottaAccent;
    }
  }

  static double _barFraction(int score) {
    final double v = score.toDouble();
    final double pct;
    if (v < 10) {
      pct = (v / 10) * 33.3;
    } else if (v < 20) {
      pct = 33.3 + ((v - 10) / 10) * 33.3;
    } else {
      pct = 66.6 + math.min((v - 20) / 10, 1.0) * 33.3;
    }
    return pct.clamp(3.0, 97.0) / 100.0;
  }

  bool _isSelected(LifestyleInputs inputs, String key) {
    switch (key) {
      case 'q':
        return inputs.quitSmoking;
      case 'b':
        return inputs.isLowerBpSelected;
      case 'w':
        return inputs.isLoseWeightSelected;
      case 'k':
        return inputs.walkThirtyMinutesDaily;
      case 'e':
        return inputs.eatHealthier;
      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final session = ref.watch(assessmentSessionProvider);
    final bool hasLive = session.hasLiveAssessment;

    final Widget header = _Rs2Header(onBack: () => _handleBack(context));

    if (auth.isAuthenticated && !hasLive) {
      return Scaffold(
        backgroundColor: AppColors.canvasBackground,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            header,
            Padding(
              padding: const EdgeInsets.all(20),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.cardSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.borderSubtle, width: 1.5),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'No risk trajectory yet',
                      style: AppTextStyles.instrumentSerif(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: AppColors.headerText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Complete an assessment first to see your 12-month risk projection and lifestyle impact.',
                      style: GoogleFonts.lexend(
                        fontSize: 14,
                        height: 20 / 14,
                        color: AppColors.deepInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final inputs = ref.watch(lifestyleInputsProvider);
    final baseline = ref.watch(simulationBaselineProvider);
    final simState = ref.watch(counterfactualSimulationProvider);
    final controller = ref.read(lifestyleInputsProvider.notifier);

    final int count = inputs.selectedOrder.length;
    final int liveProjected = RiskProjection.from(inputs, baseline: baseline).simulated;
    final _RiskTier simTier = _tierFor(liveProjected);
    final _RiskTier baseTier = _tierFor(baseline);
    final Color simColor = _tierColor(simTier);
    final String simLevelLabel = _tierLabel(simTier);
    final String baseLevelLabel = _tierLabel(baseTier);

    final String statusText;
    if (count == 0) {
      statusText = 'Tap a habit to add it';
    } else if (simTier != baseTier) {
      statusText = 'Down from $baseLevelLabel today';
    } else {
      statusText = 'A little lower than today';
    }

    return Scaffold(
      backgroundColor: AppColors.canvasBackground,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          header,
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          simLevelLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.newsreader(
                            fontSize: 36,
                            height: 42 / 36,
                            fontWeight: FontWeight.w700,
                            color: simColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          statusText,
                          textAlign: TextAlign.right,
                          style: GoogleFonts.lexend(
                            fontSize: 13,
                            height: 18 / 13,
                            fontWeight: FontWeight.w500,
                            color: count > 0
                                ? AppColors.submittedGreen
                                : AppColors.rs2SegmentLabelInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _RiskSegmentBar(
                    activeTier: simTier,
                    todayFraction: _barFraction(baseline),
                    markerFraction: _barFraction(liveProjected),
                    markerColor: simColor,
                    showTodayDot: count > 0,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      for (final String label in const <String>[
                        'Low',
                        'Moderate',
                        'High',
                      ])
                        Expanded(
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.lexend(
                              fontSize: 11.5,
                              height: 16 / 11.5,
                              color: AppColors.rs2SegmentLabelInk,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 40),
                  _MyPlanNotepad(
                    selectedHabits: inputs.selectedOrder
                        .map(
                          (k) => _habits.firstWhere(
                            (h) => h.key == k,
                            orElse: () => _habits.first,
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 22),
                  _HabitSwitchGrid(
                    habits: _habits,
                    isSelected: (key) => _isSelected(inputs, key),
                    onToggle: controller.toggleHabit,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: (count > 0 && !simState.isLoading)
                    ? () => _savePlan(context, ref)
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: count > 0
                      ? AppColors.terracottaAccent
                      : AppColors.rs2CtaDisabled,
                  disabledBackgroundColor: AppColors.rs2CtaDisabled,
                  foregroundColor: AppColors.cardSurface,
                  disabledForegroundColor: AppColors.cardSurface,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
                child: simState.isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.cardSurface,
                        ),
                      )
                    : Text(
                        count > 0 ? 'Save my plan' : 'Pick a habit to start',
                        style: GoogleFonts.lexend(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.cardSurface,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _RiskTier { low, moderate, high }

class _Rs2HabitDef {
  const _Rs2HabitDef({
    required this.key,
    required this.switchTitle,
    required this.planTitle,
    required this.switchHint,
    required this.planHint,
    this.fullWidth = false,
  });

  final String key;
  final String switchTitle;
  final String planTitle;
  final String switchHint;
  final String planHint;
  final bool fullWidth;
}

class _Rs2Header extends StatelessWidget {
  const _Rs2Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 207),
      padding: const EdgeInsets.fromLTRB(24, 52, 24, 30),
      decoration: const BoxDecoration(
        color: AppColors.headerBg,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(40)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 44,
            height: 44,
            child: OutlinedButton(
              onPressed: onBack,
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                shape: const CircleBorder(),
                side: const BorderSide(color: AppColors.cardSurface, width: 1.5),
                foregroundColor: AppColors.cardSurface,
              ),
              child: const Icon(
                Icons.chevron_left,
                size: 22,
                color: AppColors.cardSurface,
                semanticLabel: 'Back',
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Your next 12 months',
            style: GoogleFonts.newsreader(
              fontSize: 24,
              height: 28 / 24,
              fontWeight: FontWeight.w700,
              color: AppColors.cardSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'How your heart risk could change.',
            style: GoogleFonts.lexend(
              fontSize: 14,
              height: 20 / 14,
              fontWeight: FontWeight.w400,
              color: AppColors.intakeAutosaveInk,
            ),
          ),
        ],
      ),
    );
  }
}

class _RiskSegmentBar extends StatelessWidget {
  const _RiskSegmentBar({
    required this.activeTier,
    required this.todayFraction,
    required this.markerFraction,
    required this.markerColor,
    required this.showTodayDot,
  });

  final _RiskTier activeTier;
  final double todayFraction;
  final double markerFraction;
  final Color markerColor;
  final bool showTodayDot;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final double todayLeft = (width * todayFraction) - 8;
        final double markerLeft = (width * markerFraction) - 10;

        return SizedBox(
          height: 20,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 350),
                      height: 10,
                      decoration: BoxDecoration(
                        color: activeTier == _RiskTier.low
                            ? AppColors.submittedGreen
                            : AppColors.rs2LowSoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 350),
                      height: 10,
                      decoration: BoxDecoration(
                        color: activeTier == _RiskTier.moderate
                            ? AppColors.rs2Amber
                            : AppColors.rs2ModerateSoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 350),
                      height: 10,
                      decoration: BoxDecoration(
                        color: activeTier == _RiskTier.high
                            ? AppColors.terracottaAccent
                            : AppColors.rs2HighSoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                ],
              ),
              if (showTodayDot)
                Positioned(
                  left: todayLeft,
                  top: -16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        'Today',
                        style: GoogleFonts.lexend(
                          fontSize: 10.5,
                          height: 14 / 10.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.deepInk,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: AppColors.canvasBackground,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.deepInk,
                            width: 2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 500),
                curve: const Cubic(0.34, 1.3, 0.5, 1),
                left: markerLeft,
                top: 0,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 350),
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: markerColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.cardSurface, width: 3),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: AppColors.deepInk.withValues(alpha: 0.35),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MyPlanNotepad extends StatelessWidget {
  const _MyPlanNotepad({required this.selectedHabits});

  final List<_Rs2HabitDef> selectedHabits;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Container(
          decoration: BoxDecoration(
            color: AppColors.rs2Paper,
            border: Border.all(color: AppColors.rs2PaperBorder),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(8),
              topRight: Radius.circular(8),
              bottomLeft: Radius.circular(12),
              bottomRight: Radius.circular(12),
            ),
            boxShadow: <BoxShadow>[
              const BoxShadow(
                color: AppColors.rs2PaperShadowLight,
                offset: Offset(0, 3),
                spreadRadius: -1,
              ),
              const BoxShadow(
                color: AppColors.rs2PaperShadowDeep,
                offset: Offset(0, 6),
                spreadRadius: -2,
              ),
              BoxShadow(
                color: AppColors.deepInk.withValues(alpha: 0.25),
                blurRadius: 20,
                spreadRadius: -12,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        'My plan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.newsreader(
                          fontStyle: FontStyle.italic,
                          fontSize: 18,
                          height: 22 / 18,
                          fontWeight: FontWeight.w600,
                          color: AppColors.intakeSlateDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'NEXT 12 MONTHS',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: GoogleFonts.lexend(
                          fontSize: 10.5,
                          height: 14 / 10.5,
                          letterSpacing: 1.05,
                          fontWeight: FontWeight.w500,
                          color: AppColors.rs2NotepadCaption,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: CustomPaint(
                  painter: _RuledPaperPainter(),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 110),
                    child: selectedHabits.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(46, 0, 16, 0),
                            child: SizedBox(
                              height: 22,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'Your first habit goes here…',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.newsreader(
                                    fontStyle: FontStyle.italic,
                                    fontSize: 15.5,
                                    color: AppColors.rs2PlaceholderInk,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              for (final _Rs2HabitDef item in selectedHabits)
                                SizedBox(
                                  height: 22,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      0,
                                      16,
                                      0,
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        Container(
                                          width: 14,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(3),
                                            border: Border.all(
                                              color: AppColors.headerBg,
                                              width: 1.5,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            '✓',
                                            style: GoogleFonts.lexend(
                                              fontSize: 10,
                                              height: 1,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.headerBg,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            item.planTitle,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.newsreader(
                                              fontSize: 16.5,
                                              height: 22 / 16.5,
                                              fontWeight: FontWeight.w500,
                                              color: AppColors.deepInk,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          item.planHint,
                                          style: GoogleFonts.lexend(
                                            fontSize: 11,
                                            color: AppColors.submittedGreen,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: -8,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List<Widget>.generate(
              7,
              (_) => Container(
                width: 7,
                height: 16,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: const LinearGradient(
                    colors: <Color>[
                      AppColors.intakeSlateDark,
                      AppColors.rs2BinderLight,
                      AppColors.intakeSlateDark,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RuledPaperPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint linePaint = Paint()
      ..color = AppColors.rs2RuledLine
      ..strokeWidth = 1;
    for (double y = 21.5; y < size.height; y += 22) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }
    final Paint marginPaint = Paint()
      ..color = AppColors.rs2RuledMargin
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(36, 0), Offset(36, size.height), marginPaint);
  }

  @override
  bool shouldRepaint(covariant _RuledPaperPainter oldDelegate) => false;
}

class _HabitSwitchGrid extends StatelessWidget {
  const _HabitSwitchGrid({
    required this.habits,
    required this.isSelected,
    required this.onToggle,
  });

  final List<_Rs2HabitDef> habits;
  final bool Function(String key) isSelected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final List<_Rs2HabitDef> paired =
        habits.where((h) => !h.fullWidth).toList();
    final List<_Rs2HabitDef> full = habits.where((h) => h.fullWidth).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < paired.length; i += 2) ...<Widget>[
          if (i > 0) const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: _HabitSwitchTile(
                  habit: paired[i],
                  selected: isSelected(paired[i].key),
                  onTap: () => onToggle(paired[i].key),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < paired.length
                    ? _HabitSwitchTile(
                        habit: paired[i + 1],
                        selected: isSelected(paired[i + 1].key),
                        onTap: () => onToggle(paired[i + 1].key),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
        for (final _Rs2HabitDef item in full) ...<Widget>[
          const SizedBox(height: 10),
          _HabitSwitchTile(
            habit: item,
            selected: isSelected(item.key),
            onTap: () => onToggle(item.key),
          ),
        ],
      ],
    );
  }
}

class _HabitSwitchTile extends StatelessWidget {
  const _HabitSwitchTile({
    required this.habit,
    required this.selected,
    required this.onTap,
  });

  final _Rs2HabitDef habit;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: selected,
      label: habit.switchTitle,
      child: Material(
        color: selected ? AppColors.headerBg : AppColors.intakeMistFill,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? AppColors.headerBg : AppColors.intakeMistBorder,
              ),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        habit.switchTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.lexend(
                          fontSize: 14.5,
                          height: 19 / 14.5,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? AppColors.cardSurface
                              : AppColors.deepInk,
                        ),
                      ),
                      Text(
                        habit.switchHint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.lexend(
                          fontSize: 12,
                          height: 16 / 12,
                          color: selected
                              ? AppColors.rs2HabitMutedSelected
                              : AppColors.rs2HabitMutedIdle,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.cardSurface
                        : Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? AppColors.cardSurface
                          : AppColors.rs2SwitchBorderIdle,
                      width: 1.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: selected
                      ? Text(
                          '✓',
                          style: GoogleFonts.lexend(
                            fontSize: 12,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: AppColors.headerBg,
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
