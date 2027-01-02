import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/routing/route_names.dart';
import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text.dart';
import 'package:medoracle/core/widgets/app_header.dart';
import 'package:medoracle/core/widgets/disclaimer_text.dart';
import 'package:medoracle/data/models/doctor_model.dart';
import 'package:medoracle/features/assessment/providers/assessment_session_provider.dart';
import 'package:medoracle/features/doctors/widgets/doctor_card.dart';

/// RS3 — Find a Specialist (`RS3_DoctorRecommendation.dc.html`).
///
/// Lists verified specialists returned for the user's consensus assessment
/// or renders an empty state when none are registered yet.
class DoctorRecommendationScreen extends ConsumerStatefulWidget {
  const DoctorRecommendationScreen({
    super.key,
    this.onBack,
    this.backLabel = 'Back',
    this.onSelectDoctor,
    this.doctors,
  });

  /// Leaves the care finder.
  final VoidCallback? onBack;

  /// Legacy parameter retained for router signature compatibility.
  final String backLabel;

  /// Invoked when a specialist action is tapped.
  final ValueChanged<Doctor>? onSelectDoctor;

  /// Optional explicit specialists list (used in standalone widget tests).
  final List<Doctor>? doctors;

  /// Preview list used only in unauthenticated widget preview mode.
  static const List<Doctor> demoDoctors = <Doctor>[
    Doctor(
      name: 'Dr. Sarah Khan, FCPS',
      specialty: 'Interventional Cardiologist',
      clinic: 'Punjab Institute of Cardiology, Jail Road',
      distanceKm: 2.5,
      nextAvailable: 'Today',
      rating: 4.9,
      reviewsCount: 120,
      acceptingPatients: true,
    ),
    Doctor(
      name: 'Dr. Tariq Mahmood, MD',
      specialty: 'General Cardiologist',
      clinic: 'Hameed Latif Hospital, Ferozepur Road',
      distanceKm: 4.1,
      nextAvailable: 'Tomorrow',
      rating: 4.7,
      reviewsCount: 85,
      acceptingPatients: false,
    ),
  ];

  @override
  ConsumerState<DoctorRecommendationScreen> createState() =>
      _DoctorRecommendationScreenState();
}

class _DoctorRecommendationScreenState
    extends ConsumerState<DoctorRecommendationScreen> {
  bool _infoOpen = false;

  void _handleBack(BuildContext context) {
    final VoidCallback? backCb = widget.onBack;
    if (backCb != null) {
      backCb();
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.resultsReports);
    }
  }

  void _showClinicNotice(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _specialistNoun(String? specialty) {
    if (specialty == null || specialty.trim().isEmpty) {
      return 'Cardiologist';
    }
    final String trimmed = specialty.trim();
    if (trimmed.toLowerCase() == 'cardiology') return 'Cardiologist';
    if (trimmed.toLowerCase() == 'endocrinology') return 'Endocrinologist';
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final session = ref.watch(assessmentSessionProvider);
    final bool isLiveSession =
        auth.isAuthenticated || session.hasLiveAssessment;

    final List<Doctor> effectiveDoctors = widget.doctors ??
        (isLiveSession
            ? session.doctors
            : DoctorRecommendationScreen.demoDoctors);
    final String? recommendedSpecialty = session.recommendedSpecialty;
    final String specialistNoun = _specialistNoun(recommendedSpecialty);
    final String primaryCondition =
        session.primaryConditionTitle ?? 'Coronary Artery Disease';

    return Scaffold(
      backgroundColor: AppColors.rs3PageBg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppHeader(
            title: 'Find a Specialist',
            subtitle: 'Ranked by match, rating and distance',
            onBack: () => _handleBack(context),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                    decoration: BoxDecoration(
                      color: AppColors.secondarySurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text.rich(
                                  TextSpan(
                                    style: AppText.jakarta(
                                      size: 15,
                                      height: 22 / 15,
                                      weight: FontWeight.w500,
                                      color: AppColors.doctorInk,
                                    ),
                                    children: <InlineSpan>[
                                      const TextSpan(
                                        text:
                                            'Based on your recent assessment, we recommend consulting a ',
                                      ),
                                      TextSpan(
                                        text: specialistNoun,
                                        style: AppText.jakarta(
                                          size: 15,
                                          height: 22 / 15,
                                          weight: FontWeight.w800,
                                          color: AppColors.doctorInk,
                                        ),
                                      ),
                                      const TextSpan(text: '.'),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 44,
                              height: 44,
                              child: IconButton(
                                onPressed: () =>
                                    setState(() => _infoOpen = !_infoOpen),
                                tooltip: 'Why this specialty?',
                                icon: const Icon(
                                  Icons.info_outline_rounded,
                                  size: 22,
                                  color: AppColors.lineBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_infoOpen) ...<Widget>[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.only(top: 10, right: 8),
                            decoration: const BoxDecoration(
                              border: Border(
                                top: BorderSide(color: AppColors.line),
                              ),
                            ),
                            child: Text(
                              'This is a specialty match based on your assessment result for $primaryCondition. It helps you find the right kind of doctor for a second opinion. It is not a diagnosis.',
                              style: AppText.jakarta(
                                size: 13,
                                height: 19 / 13,
                                weight: FontWeight.w500,
                                color: AppColors.lineBlue,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (effectiveDoctors.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.line, width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            'No verified specialists available yet',
                            style: AppText.newsreader(
                              size: 24,
                              weight: FontWeight.w700,
                              color: AppColors.slate,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            recommendedSpecialty != null &&
                                    recommendedSpecialty.isNotEmpty
                                ? 'Your assessment recommends consulting a $recommendedSpecialty specialist, but no verified local doctors are registered for this specialty yet.'
                                : 'Complete an assessment or add verified local specialists to view recommendations here.',
                            style: AppText.jakarta(
                              size: 14,
                              height: 20 / 14,
                              color: AppColors.doctorInk,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    for (int index = 0;
                        index < effectiveDoctors.length;
                        index++) ...<Widget>[
                      if (index > 0) const SizedBox(height: 16),
                      DoctorCard(
                        doctor: effectiveDoctors[index],
                        isTopMatch: index == 0,
                        onTap: () => widget.onSelectDoctor
                            ?.call(effectiveDoctors[index]),
                        onCallClinic: () {
                          widget.onSelectDoctor?.call(effectiveDoctors[index]);
                          _showClinicNotice(
                            context,
                            effectiveDoctors[index].phone ??
                                'Contact ${effectiveDoctors[index].clinic}',
                          );
                        },
                        onDirections: () {
                          widget.onSelectDoctor?.call(effectiveDoctors[index]);
                          _showClinicNotice(
                            context,
                            effectiveDoctors[index].clinic,
                          );
                        },
                      ),
                    ],
                  const SizedBox(height: 20),
                  const DisclaimerText(),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 54,
                    child: OutlinedButton.icon(
                      onPressed: () => _showClinicNotice(
                        context,
                        'Showing all ${recommendedSpecialty ?? 'Cardiology'} specialists available.',
                      ),
                      icon: const Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: AppColors.doctorInk,
                      ),
                      label: Text(
                        'Search Other Specialties',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.jakarta(
                          size: 16,
                          weight: FontWeight.w800,
                          color: AppColors.doctorInk,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.white,
                        side: const BorderSide(
                          color: AppColors.line,
                          width: 1.5,
                        ),
                        shape: const StadiumBorder(),
                      ),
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
}
