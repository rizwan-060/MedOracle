import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import 'review_card_shell.dart';

class ReviewSymptomsCardBody extends StatelessWidget {
  const ReviewSymptomsCardBody({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const ReviewSectionLabel(label: 'REPORTED SYMPTOMS'),
        const SizedBox(height: 2),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: const <Widget>[
            ReviewChip(label: 'Headache'),
            ReviewChip(label: 'Fatigue'),
            ReviewChip(label: 'Chest Pain'),
          ],
        ),
        const SizedBox(height: 2),
        const ReviewSectionLabel(label: 'BODY LOCATION'),
        const SizedBox(height: 2),
        SizedBox(
          height: 80,
          child: Row(
            children: <Widget>[
              Container(
                width: 60,
                height: 80,
                decoration: BoxDecoration(
                  color: AppColors.canvasBackground,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.headerText.withValues(alpha: 0.20),
                  ),
                ),
                child: CustomPaint(painter: const _MiniBodyPainter()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: const <Widget>[
                        ReviewChip(label: 'Head'),
                        SizedBox(width: 6),
                        ReviewChip(label: 'Chest'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '2 pins placed',
                      style: AppText.lexend(
                        size: 13.5,
                        weight: FontWeight.w400,
                        color: AppColors.headerText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        const ReviewSectionLabel(label: 'SEVERITY & DURATION'),
        const SizedBox(height: 2),
        Container(
          height: 108,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.canvasBackground,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'Moderate',
                    style: AppText.lexend(
                      size: 15,
                      weight: FontWeight.w600,
                      color: AppColors.reviewInk,
                    ),
                  ),
                  Text(
                    '6 / 10',
                    style: AppText.lexend(
                      size: 15,
                      weight: FontWeight.w600,
                      color: AppColors.reviewInk,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  for (int i = 0; i < 10; i++)
                    Container(
                      width: 24,
                      height: 8,
                      color: i < 6
                          ? AppColors.headerText
                          : AppColors.headerText.withValues(alpha: 0.20),
                    ),
                ],
              ),
              Row(
                children: <Widget>[
                  Text(
                    'Duration',
                    style: AppText.lexend(
                      size: 13.5,
                      weight: FontWeight.w400,
                      color: AppColors.headerText,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '3 days',
                    style: AppText.lexend(
                      size: 15,
                      weight: FontWeight.w600,
                      color: AppColors.reviewInk,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        const ReviewSectionLabel(label: 'TRIGGERS'),
        const SizedBox(height: 2),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: const <Widget>[
            ReviewChip(label: 'Exertion'),
            ReviewChip(label: 'Stress'),
            ReviewChip(label: 'After meals'),
          ],
        ),
      ],
    );
  }
}

class ReviewClinicalCardBody extends StatelessWidget {
  const ReviewClinicalCardBody({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: const <Widget>[
        ReviewSectionLabel(label: 'ACTIVE CONDITIONS'),
        SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            ReviewChip(label: 'Hypertension'),
            ReviewChip(label: 'Dyslipidemia'),
          ],
        ),
        SizedBox(height: 10),
        ReviewSectionLabel(label: 'CURRENT MEDICATIONS'),
        SizedBox(height: 4),
        ReviewDataRow(label: 'Amlodipine 5 mg', value: 'Once daily'),
        ReviewDataRow(label: 'Metformin 500 mg', value: 'Twice daily'),
        SizedBox(height: 10),
        ReviewSectionLabel(label: 'KNOWN ALLERGIES'),
        SizedBox(height: 4),
        ReviewChip(label: 'Penicillin', terracotta: true),
        SizedBox(height: 10),
        ReviewSectionLabel(label: 'FAMILY HISTORY'),
        SizedBox(height: 4),
        ReviewDataRow(label: 'Father', value: 'Heart attack at 52'),
        ReviewDataRow(label: 'Mother', value: 'Type 2 diabetes at 61'),
      ],
    );
  }
}

class ReviewLabsCardBody extends StatelessWidget {
  const ReviewLabsCardBody({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const ReviewSectionLabel(label: 'BODY'),
        const SizedBox(height: 2),
        const ReviewDataRow(height: 28, label: 'Height', value: '5 ft 9 in'),
        const ReviewDataRow(height: 28, label: 'Weight', value: '172 lbs'),
        const ReviewDataRow(height: 28, label: 'Waist', value: '34 in'),
        const SizedBox(height: 8),
        const ReviewSectionLabel(label: 'HEART VITALS'),
        const SizedBox(height: 2),
        Container(
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.canvasBackground,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                'Blood pressure',
                style: AppText.lexend(
                  size: 13.5,
                  weight: FontWeight.w400,
                  color: AppColors.headerText,
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  Text(
                    '120/80',
                    style: AppText.lexend(
                      size: 26,
                      weight: FontWeight.w600,
                      color: AppColors.reviewInk,
                      height: 32 / 26,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'mmHg',
                    style: AppText.lexend(
                      size: 12.5,
                      weight: FontWeight.w400,
                      color: AppColors.headerText,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const ReviewSectionLabel(label: 'BLOOD TEST PANEL'),
        const SizedBox(height: 2),
        const _BloodPanelRow(
          label: 'HbA1c',
          badge: 'In range < 5.7',
          value: '5.4',
          unit: '%',
        ),
        const _BloodPanelRow(
          label: 'Total cholesterol',
          badge: 'In range < 200',
          value: '195',
          unit: 'mg/dL',
        ),
        const _BloodPanelRow(
          label: 'LDL cholesterol',
          badge: 'High < 100',
          value: '112',
          unit: 'mg/dL',
          high: true,
        ),
        const _BloodPanelRow(
          label: 'Serum creatinine',
          badge: 'In range 0.6-1.3',
          value: '1.0',
          unit: 'mg/dL',
        ),
        const _BloodPanelRow(
          label: 'Fasting glucose',
          badge: 'In range 70-99',
          value: '92',
          unit: 'mg/dL',
        ),
      ],
    );
  }
}

class _BloodPanelRow extends StatelessWidget {
  const _BloodPanelRow({
    required this.label,
    required this.badge,
    required this.value,
    required this.unit,
    this.high = false,
  });

  final String label;
  final String badge;
  final String value;
  final String unit;
  final bool high;

  @override
  Widget build(BuildContext context) {
    final Color accent =
        high ? AppColors.terracottaAccent : AppColors.headerText;
    return Container(
      height: 28,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.headerText.withValues(alpha: 0.15),
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                style: AppText.lexend(
                  size: 13.5,
                  weight: FontWeight.w400,
                  color: AppColors.headerText,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            height: 18,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: accent.withValues(alpha: 0.30)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                badge,
                style: AppText.lexend(size: 11.5, weight: FontWeight.w500, color: accent),
              ),
            ),
          ),
          const Spacer(),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  Text(
                    value,
                    style: AppText.lexend(
                      size: 15,
                      weight: FontWeight.w600,
                      color: AppColors.reviewInk,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    unit,
                    style: AppText.lexend(
                      size: 12.5,
                      weight: FontWeight.w400,
                      color: AppColors.headerText,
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

class ReviewLabRecordCardBody extends StatelessWidget {
  const ReviewLabRecordCardBody({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const ReviewSectionLabel(label: 'TEST DETAILS'),
        const SizedBox(height: 2),
        const ReviewDataRow(label: 'Test date', value: '12 Oct 2026'),
        const ReviewDataRow(label: 'Lab / clinic', value: 'City Diagnostics'),
        const _FastingRow(),
        const SizedBox(height: 2),
        const ReviewSectionLabel(label: 'LAB REPORT'),
        const SizedBox(height: 2),
        Container(
          height: 171,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.canvasBackground,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.headerText.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 72,
                height: 120,
                decoration: BoxDecoration(
                  color: AppColors.cardSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.description_outlined,
                  size: 28,
                  color: AppColors.headerText.withValues(alpha: 0.50),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'lab-report-12-oct.jpg',
                        style: AppText.lexend(
                          size: 14.5,
                          weight: FontWeight.w600,
                          color: AppColors.reviewInk,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '1.2 MB photo of report',
                      style: AppText.lexend(
                        size: 12.5,
                        weight: FontWeight.w400,
                        color: AppColors.headerText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      height: 24,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: AppColors.headerText.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.headerText.withValues(alpha: 0.30),
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Uploaded',
                          style: AppText.lexend(
                            size: 12,
                            weight: FontWeight.w500,
                            color: AppColors.headerText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FastingRow extends StatelessWidget {
  const _FastingRow();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 30,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.headerText.withValues(alpha: 0.15),
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'Fasting when tested',
              style: AppText.lexend(
                size: 13.5,
                weight: FontWeight.w400,
                color: AppColors.headerText,
              ),
            ),
          ),
          Container(
            width: 40,
            height: 23,
            padding: const EdgeInsets.only(right: 2),
            decoration: BoxDecoration(
              color: AppColors.headerText,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: 17,
                height: 17,
                decoration: BoxDecoration(
                  color: AppColors.cardSurface,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            'Yes',
            style: AppText.lexend(
              size: 13.5,
              weight: FontWeight.w500,
              color: AppColors.headerText,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniBodyPainter extends CustomPainter {
  const _MiniBodyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = AppColors.headerText
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final double cx = size.width / 2;
    canvas.drawCircle(Offset(cx, 14), 7, paint);
    canvas.drawLine(Offset(cx, 23), Offset(cx, 50), paint);
    canvas.drawLine(Offset(cx - 12, 32), Offset(cx + 12, 32), paint);
    canvas.drawLine(Offset(cx, 50), Offset(cx - 10, 72), paint);
    canvas.drawLine(Offset(cx, 50), Offset(cx + 10, 72), paint);
  }

  @override
  bool shouldRepaint(covariant _MiniBodyPainter oldDelegate) => false;
}
