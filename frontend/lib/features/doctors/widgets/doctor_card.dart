import 'package:material_ui/material_ui.dart';
import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text.dart';
import 'package:medoracle/data/models/doctor_model.dart';

/// Specialist card matching `design_refs/RS3_DoctorRecommendation.dc.html`.
class DoctorCard extends StatelessWidget {
  const DoctorCard({
    super.key,
    required this.doctor,
    this.isTopMatch = false,
    this.onTap,
    this.onCallClinic,
    this.onDirections,
  });

  final Doctor doctor;
  final bool isTopMatch;
  final VoidCallback? onTap;
  final VoidCallback? onCallClinic;
  final VoidCallback? onDirections;

  @override
  Widget build(BuildContext context) {
    final bool accepting = doctor.acceptingPatients == true;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isTopMatch
                  ? AppColors.lineBlue
                  : AppColors.lineBlue.withValues(alpha: 0.45),
              width: isTopMatch ? 2 : 1,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: AppColors.doctorInk.withValues(alpha: 0.14),
                blurRadius: 24,
                spreadRadius: -12,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (isTopMatch) ...<Widget>[
                Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: AppColors.secondarySurface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: AppColors.lineBlue,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Top match',
                        style: AppText.jakarta(
                          size: 12,
                          weight: FontWeight.w800,
                          color: AppColors.lineBlue,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppColors.secondarySurface,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.white, width: 2),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: AppColors.doctorInk.withValues(alpha: 0.16),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      doctor.initials,
                      style: AppText.jakarta(
                        size: 19,
                        weight: FontWeight.w800,
                        color: AppColors.lineBlue,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          doctor.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.jakarta(
                            size: 17,
                            height: 23 / 17,
                            weight: FontWeight.w800,
                            color: AppColors.doctorInk,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          doctor.specialty,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.jakarta(
                            size: 14,
                            height: 20 / 14,
                            weight: FontWeight.w600,
                            color: AppColors.grey,
                          ),
                        ),
                        if (doctor.rating != null || doctor.experienceYears > 0) ...<Widget>[
                          const SizedBox(height: 4),
                          Row(
                            children: <Widget>[
                              if (doctor.rating != null) ...<Widget>[
                                const Icon(
                                  Icons.star_rounded,
                                  size: 16,
                                  color: AppColors.rs3StarGold,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  doctor.rating!.toStringAsFixed(1),
                                  style: AppText.jakarta(
                                    size: 14,
                                    weight: FontWeight.w800,
                                    color: AppColors.doctorInk,
                                  ),
                                ),
                                if (doctor.reviewsCount != null) ...<Widget>[
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      '(${doctor.reviewsCount} reviews)',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.jakarta(
                                        size: 14,
                                        weight: FontWeight.w500,
                                        color: AppColors.grey,
                                      ),
                                    ),
                                  ),
                                ],
                              ] else
                                Text(
                                  '${doctor.experienceYears} yrs experience',
                                  style: AppText.jakarta(
                                    size: 13.5,
                                    weight: FontWeight.w500,
                                    color: AppColors.grey,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: accepting ? AppColors.greenSurface : AppColors.intakeRowFill,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: accepting
                        ? AppColors.rs3AcceptingBorder
                        : AppColors.line,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (accepting)
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: AppColors.green,
                          shape: BoxShape.circle,
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: AppColors.green.withValues(alpha: 0.22),
                              spreadRadius: 3,
                            ),
                          ],
                        ),
                      )
                    else
                      const Icon(
                        Icons.schedule_rounded,
                        size: 15,
                        color: AppColors.lineBlue,
                      ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        accepting
                            ? 'Accepting Patients'
                            : 'Next available: ${doctor.nextAvailable}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.jakarta(
                          size: 13,
                          weight: FontWeight.w800,
                          color: accepting ? AppColors.green : AppColors.doctorInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: AppColors.grey,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: AppText.jakarta(
                          size: 14,
                          height: 20 / 14,
                          weight: FontWeight.w500,
                          color: AppColors.lineBlue,
                        ),
                        children: <InlineSpan>[
                          TextSpan(text: '${doctor.clinic} \u00B7 '),
                          TextSpan(
                            text: doctor.distanceLabel,
                            style: AppText.jakarta(
                              size: 14,
                              height: 20 / 14,
                              weight: FontWeight.w800,
                              color: AppColors.doctorInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: onCallClinic ?? onTap,
                        icon: const Icon(Icons.phone_outlined, size: 18),
                        label: const Text(
                          'Call Clinic',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.orangeRed,
                          foregroundColor: AppColors.white,
                          elevation: 0,
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          textStyle: AppText.jakarta(
                            size: 14.5,
                            weight: FontWeight.w800,
                            color: AppColors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        onPressed: onDirections ?? onTap,
                        icon: const Icon(
                          Icons.near_me_outlined,
                          size: 18,
                          color: AppColors.lineBlue,
                        ),
                        label: Text(
                          'Directions',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.jakarta(
                            size: 14.5,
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
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
