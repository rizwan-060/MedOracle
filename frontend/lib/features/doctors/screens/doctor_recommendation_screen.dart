import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text_styles.dart';
import 'package:medoracle/core/widgets/disclaimer_text.dart';
import 'package:medoracle/core/widgets/glass_pill_button.dart';
import 'package:medoracle/core/widgets/gradient_cta_button.dart';
import 'package:medoracle/data/models/doctor_model.dart';
import 'package:medoracle/features/assessment/providers/assessment_session_provider.dart';
import 'package:medoracle/features/doctors/widgets/doctor_card.dart';

// Added import for the AssessmentHeader
import 'package:medoracle/features/assessment/widgets/assessment_header.dart';

/// Care finder - specialist recommendations matching the assessment.
///
/// Lists verified specialists returned for the user's consensus assessment
/// or renders an empty state when none are registered yet.
class DoctorRecommendationScreen extends ConsumerWidget {
  const DoctorRecommendationScreen({
    super.key,
    this.onBack,
    this.backLabel = 'Back',
    this.onSelectDoctor,
    this.doctors,
  });

  /// Leaves the care finder.
  final VoidCallback? onBack;

  /// Label shown on the footer back pill.
  final String backLabel;

  /// Invoked when a specialist is picked.
  final ValueChanged<Doctor>? onSelectDoctor;

  /// Optional explicit specialists list (used in standalone widget tests).
  final List<Doctor>? doctors;

  /// Placeholder list used only in unauthenticated widget preview mode.
  static const List<Doctor> demoDoctors = <Doctor>[
    Doctor(
      name: 'Dr. Amara Osei',
      specialty: 'Cardiologist',
      clinic: 'Northgate Heart Centre',
      distanceKm: 1.4,
      nextAvailable: 'Tomorrow, 09:20',
      experienceYears: 12,
    ),
    Doctor(
      name: 'Dr. Ravi Menon',
      specialty: 'Cardiologist',
      clinic: 'Riverside Cardiology',
      distanceKm: 3.8,
      nextAvailable: 'Thu, 14:40',
      experienceYears: 8,
    ),
    Doctor(
      name: 'Dr. Sofia Lindqvist',
      specialty: 'Preventive cardiology',
      clinic: 'St. Anne Medical Group',
      distanceKm: 5.2,
      nextAvailable: 'Mon, 11:05',
      experienceYears: 15,
    ),
  ];

  void _placeholder(BuildContext context, String destination) {
    debugPrint(
      '[MedOracle] TODO: route to "$destination" from '
      'DoctorRecommendationScreen.',
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('TODO: route to $destination')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final session = ref.watch(assessmentSessionProvider);
    final bool isLiveSession = auth.isAuthenticated || session.hasLiveAssessment;

    final List<Doctor> effectiveDoctors = doctors ??
        (isLiveSession ? session.doctors : demoDoctors);
    final String? recommendedSpecialty = session.recommendedSpecialty;
    final String headline = isLiveSession
        ? (recommendedSpecialty != null && recommendedSpecialty.isNotEmpty
            ? '$recommendedSpecialty specialists near you'
            : 'Specialists near you')
        : 'Cardiologists near you';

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
                  onClose: onBack ?? () => _placeholder(context, 'close'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const SizedBox(height: 18),
                      const Text('CARE NEAR YOU', style: AppTextStyles.eyebrow),
                      const SizedBox(height: 8),
                      Text(
                        headline,
                        style: AppTextStyles.resultsHeadline,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Specialists who can review your result and set up the next '
                        'steps with you.',
                        style: AppTextStyles.resultsBody,
                      ),
                      const SizedBox(height: 22),
                      if (effectiveDoctors.isEmpty)
                        Container(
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
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Text(
                                'No verified specialists available yet',
                                style: AppTextStyles.instrumentSerif(
                                  fontSize: 24.0,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.headerText,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                recommendedSpecialty != null &&
                                        recommendedSpecialty.isNotEmpty
                                    ? 'Your assessment recommends consulting a $recommendedSpecialty specialist, but no verified local doctors are registered for this specialty yet.'
                                    : 'Complete an assessment or add verified local specialists to view recommendations here.',
                                style: AppTextStyles.resultsBody,
                              ),
                            ],
                          ),
                        )
                      else
                        for (int index = 0;
                            index < effectiveDoctors.length;
                            index++) ...<Widget>[
                          if (index > 0) const SizedBox(height: 12),
                          DoctorCard(
                            doctor: effectiveDoctors[index],
                            onTap: () =>
                                onSelectDoctor?.call(effectiveDoctors[index]),
                          ),
                        ],
                      const SizedBox(height: 24),
                      const DisclaimerText(),
                      const SizedBox(height: 16),
                      if (effectiveDoctors.isNotEmpty) ...<Widget>[
                        GradientCtaButton(
                          label: 'Book the earliest slot',
                          onPressed: () => _placeholder(context, 'booking'),
                        ),
                        const SizedBox(height: 10),
                      ],
                      GlassPillButton.footer(
                        label: backLabel,
                        onTap: onBack ?? () => _placeholder(context, 'back'),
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