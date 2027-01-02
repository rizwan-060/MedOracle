import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/as3_symptoms_provider.dart';
import '../widgets/assessment_chrome.dart';
import '../../../core/theme/app_text.dart';
import '../widgets/symptom_body_map.dart';
import '../widgets/symptom_reference_cards.dart';
import '../widgets/symptom_search_and_chips.dart';

/// AS3 — symptoms, location, severity/duration, triggers and notes.
class SymptomsReviewScreen extends ConsumerStatefulWidget {
  const SymptomsReviewScreen({super.key});

  static const String routePath = RouteNames.step3Symptoms;

  @override
  ConsumerState<SymptomsReviewScreen> createState() =>
      _SymptomsReviewScreenState();
}

class _SymptomsReviewScreenState extends ConsumerState<SymptomsReviewScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _symptomController;
  late final TextEditingController _triggerController;
  late final TextEditingController _notesController;

  final ScrollController _scrollController = ScrollController();
  final FocusNode _triggerFocus = FocusNode();
  final FocusNode _notesFocus = FocusNode();
  final GlobalKey _triggerInputKey = GlobalKey();
  final GlobalKey _notesKey = GlobalKey();

  double _lastViewInsetsBottom = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final As3SymptomsState state = ref.read(as3SymptomsProvider);
    _symptomController = TextEditingController(text: state.symptomQuery);
    _triggerController = TextEditingController(text: state.triggerDraft);
    _notesController = TextEditingController(text: state.notes);
    _triggerFocus.addListener(_onTriggerFocusChanged);
    _notesFocus.addListener(_onNotesFocusChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _triggerFocus.removeListener(_onTriggerFocusChanged);
    _notesFocus.removeListener(_onNotesFocusChanged);
    _scrollController.dispose();
    _triggerFocus.dispose();
    _notesFocus.dispose();
    _symptomController.dispose();
    _triggerController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (_triggerFocus.hasFocus) {
      _scrollTargetIntoView(_triggerInputKey);
    } else if (_notesFocus.hasFocus) {
      _scrollTargetIntoView(_notesKey);
    }
  }

  void _onTriggerFocusChanged() {
    if (_triggerFocus.hasFocus) {
      _scrollTargetIntoView(_triggerInputKey);
    }
  }

  void _onNotesFocusChanged() {
    if (_notesFocus.hasFocus) {
      _scrollTargetIntoView(_notesKey);
    }
  }

  void _scrollTargetIntoView(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final BuildContext? targetContext = key.currentContext;
      if (targetContext == null) return;
      Scrollable.ensureVisible(
        targetContext,
        alignment: 0.85,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _addSymptom(As3SymptomsController controller) {
    controller.addSymptom(_symptomController.text);
    _symptomController.clear();
  }

  void _addTrigger(As3SymptomsController controller, String value) {
    controller.addCustomTrigger(value.isEmpty ? _triggerController.text : value);
    _triggerController.clear();
    _triggerFocus.unfocus();
  }

  void _openTriggerInput(As3SymptomsController controller) {
    controller.toggleTriggerInput();
    _triggerController.clear();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(as3SymptomsProvider).triggerInputOpen) {
        _triggerFocus.requestFocus();
        _scrollTargetIntoView(_triggerInputKey);
      }
    });
  }

  void _openNotesInput(As3SymptomsController controller) {
    controller.toggleNotes();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(as3SymptomsProvider).notesOpen) {
        _notesFocus.requestFocus();
        _scrollTargetIntoView(_notesKey);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final As3SymptomsState state = ref.watch(as3SymptomsProvider);
    final As3SymptomsController controller =
        ref.read(as3SymptomsProvider.notifier);
    final double viewInsetsBottom = MediaQuery.of(context).viewInsets.bottom;

    if (viewInsetsBottom != _lastViewInsetsBottom) {
      _lastViewInsetsBottom = viewInsetsBottom;
      if (viewInsetsBottom > 0) {
        if (_triggerFocus.hasFocus || state.triggerInputOpen) {
          _scrollTargetIntoView(_triggerInputKey);
        } else if (_notesFocus.hasFocus || state.notesOpen) {
          _scrollTargetIntoView(_notesKey);
        }
      }
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: AppColors.canvasBackground,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AssessmentHeader(
            title: "How you're feeling",
            filledSteps: 3,
            onBack: () => context.go(RouteNames.step2b),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(24, 28, 24, 24 + viewInsetsBottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(
                    height: 36,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Tell us what is bothering you. Add a symptom, show '
                        'where it hurts, then rate it.',
                        maxLines: 2,
                        style: AppText.lexend(
                          size: 13,
                          weight: FontWeight.w400,
                          color: AppColors.intakeSlateDark,
                          height: 18 / 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _ReferenceHeading(
                    label: 'Symptoms',
                    size: 26,
                    height: 32,
                  ),
                  const SizedBox(height: 4),
                  const _ReferenceBody(
                    'What are you feeling right now?',
                    height: 18,
                  ),
                  const SizedBox(height: 16),
                  SymptomSearchAndChips(
                    controller: _symptomController,
                    symptoms: state.symptoms,
                    suggestions: state.matchingSuggestions,
                    onQueryChanged: (String value) {
                      controller.setSymptomQuery(value);
                      setState(() {});
                    },
                    onAdd: () => _addSymptom(controller),
                    onSuggestionTap: (String value) {
                      _symptomController.text = value;
                      controller.chooseSuggestion(value);
                      setState(() {});
                    },
                    onRemove: controller.removeSymptom,
                  ),
                  const SizedBox(height: 36),
                  const SymptomsDivider(),
                  const SizedBox(height: 36),
                  const _ReferenceHeading(
                    label: 'Location',
                    size: 22,
                    height: 28,
                    centered: true,
                  ),
                  const SizedBox(height: 4),
                  const _ReferenceBody(
                    'Tap the spot on the body. You can pick more than one.',
                    height: 18,
                    centered: true,
                  ),
                  const SizedBox(height: 20),
                  SymptomBodyMap(
                    selected: state.selectedLocations,
                    onToggle: controller.toggleLocation,
                  ),
                  const SizedBox(height: 36),
                  const SymptomsDivider(),
                  const SizedBox(height: 36),
                  SeverityDurationCard(
                    metric: state.metric,
                    value: state.metricLabel,
                    onMetricChanged: controller.setMetric,
                    onDecrement: controller.decrement,
                    onIncrement: controller.increment,
                  ),
                  const SizedBox(height: 16),
                  TriggersCard(
                    selected: state.selectedTriggers,
                    customTriggers: state.customTriggers,
                    inputOpen: state.triggerInputOpen,
                    draftController: _triggerController,
                    triggerFocusNode: _triggerFocus,
                    triggerInputKey: _triggerInputKey,
                    onToggle: controller.toggleTrigger,
                    onToggleInput: () => _openTriggerInput(controller),
                    onDraftChanged: controller.setTriggerDraft,
                    onAdd: (String value) => _addTrigger(controller, value),
                  ),
                  const SizedBox(height: 36),
                  NotesPill(
                    key: _notesKey,
                    open: state.notesOpen,
                    controller: _notesController,
                    focusNode: _notesFocus,
                    onToggle: () => _openNotesInput(controller),
                    onChanged: controller.setNotes,
                  ),
                ],
              ),
            ),
          ),
          AssessmentFooter(
            ctaLabel: 'Next: Labs & Vitals',
            ctaEnabled: true,
            ctaColor: AppColors.primaryAccent,
            onBack: () => context.go(RouteNames.step2b),
            onContinue: () => context.go(RouteNames.step4Labs),
          ),
        ],
      ),
    );
  }
}

class _ReferenceHeading extends StatelessWidget {
  const _ReferenceHeading({
    required this.label,
    required this.size,
    required this.height,
    this.centered = false,
  });

  final String label;
  final double size;
  final double height;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: centered ? Alignment.center : Alignment.centerLeft,
        child: Text(
          label,
          maxLines: 1,
          style: AppText.newsreader(
            size: size,
            weight: FontWeight.w600,
            color: AppColors.intakeInk,
            height: height / size,
          ),
        ),
      ),
    );
  }
}

class _ReferenceBody extends StatelessWidget {
  const _ReferenceBody(this.label, {required this.height, this.centered = false});

  final String label;
  final double height;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: centered ? Alignment.center : Alignment.centerLeft,
        child: Text(
          label,
          maxLines: 1,
          style: AppText.lexend(
            size: 13,
            weight: FontWeight.w400,
            color: AppColors.intakeSlateDark,
            height: height / 13,
          ),
        ),
      ),
    );
  }
}
