import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/as4_labs_vitals_provider.dart';
import '../widgets/assessment_chrome.dart';
import '../../../core/theme/app_text.dart';
import '../widgets/labs_vitals_cards.dart';

/// AS4 — Labs & Vitals accordion with heart vitals, blood tests and lab details.
class LabsAndVitalsScreen extends ConsumerStatefulWidget {
  const LabsAndVitalsScreen({super.key});

  static const String routePath = RouteNames.step4Labs;

  @override
  ConsumerState<LabsAndVitalsScreen> createState() =>
      _LabsAndVitalsScreenState();
}

class _LabsAndVitalsScreenState extends ConsumerState<LabsAndVitalsScreen> {
  late final List<TextEditingController> _bloodControllers;
  late final TextEditingController _clinicController;

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  void initState() {
    super.initState();
    final As4LabsState state = ref.read(as4LabsProvider);
    _bloodControllers = <TextEditingController>[
      for (final As4BloodField field in state.bloodFields)
        TextEditingController(text: field.value),
    ];
    _clinicController = TextEditingController(text: state.labClinic);
  }

  @override
  void dispose() {
    for (final TextEditingController controller in _bloodControllers) {
      controller.dispose();
    }
    _clinicController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(As4LabsController controller) async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked == null) return;
    controller.setTestDate(
      '${picked.day} ${_months[picked.month - 1]} ${picked.year}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final As4LabsState state = ref.watch(as4LabsProvider);
    final As4LabsController controller = ref.read(as4LabsProvider.notifier);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: AppColors.canvasBackground,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AssessmentHeader(
            title: 'Labs & vitals',
            filledSteps: 4,
            onBack: () => context.go(RouteNames.step3Symptoms),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 66,
                      height: 23,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.intakeSlateDark.withValues(
                            alpha: 0.70,
                          ),
                        ),
                      ),
                      child: Text(
                        'Optional',
                        style: AppText.lexend(
                          size: 11,
                          weight: FontWeight.w500,
                          color: AppColors.intakeSlateDark,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 20,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Add what you have and skip the rest. Tap a row to open it.',
                        maxLines: 1,
                        style: AppText.lexend(
                          size: 13.5,
                          weight: FontWeight.w400,
                          color: AppColors.intakeSlateDark,
                          height: 20 / 13.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  LabsAccordionCard(
                    title: 'Heart Vitals',
                    status: '2 of 2 added',
                    open: state.heartOpen,
                    onToggle: controller.toggleHeart,
                    child: HeartVitalsContent(
                      systolic: state.systolic,
                      diastolic: state.diastolic,
                      onChange: controller.changeVital,
                    ),
                  ),
                  const SizedBox(height: 19),
                  LabsAccordionCard(
                    title: 'Blood Test Results',
                    status: state.bloodStatus,
                    open: state.bloodOpen,
                    onToggle: controller.toggleBlood,
                    child: BloodTestContent(
                      fields: state.bloodFields,
                      controllers: _bloodControllers,
                      onChanged: (int index) => (String value) {
                        controller.setBloodField(index, value);
                      },
                    ),
                  ),
                  const SizedBox(height: 19),
                  LabsAccordionCard(
                    title: 'Lab Record Details',
                    status: state.detailsStatus,
                    open: state.detailsOpen,
                    onToggle: controller.toggleDetails,
                    child: LabDetailsContent(
                      testDate: state.testDate,
                      labClinic: state.labClinic,
                      clinicController: _clinicController,
                      uploadedFileName: state.uploadedFileName,
                      onPickDate: () => _pickDate(controller),
                      onClinicChanged: controller.setLabClinic,
                      onUpload: () =>
                          controller.setUploadedFileName('lab-report.pdf'),
                      onRemove: controller.removeUploadedFile,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AssessmentFooter(
            ctaLabel: 'Next: Review & Confirm',
            ctaEnabled: true,
            ctaColor: AppColors.terracottaAccent,
            onBack: () => context.go(RouteNames.step3Symptoms),
            onContinue: () => context.go(RouteNames.step5Review),
            backBorderColor: AppColors.headerText,
          ),
        ],
      ),
    );
  }
}
