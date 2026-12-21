// lib/features/onboarding/widgets/screen3_illustration.dart

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text_styles.dart';

class Screen3Illustration extends StatefulWidget {
  const Screen3Illustration({super.key});

  @override
  State<Screen3Illustration> createState() => _Screen3IllustrationState();
}

class _Screen3IllustrationState extends State<Screen3Illustration> {
  int _selectedTab = 1; // 0=30 Days, 1=6 Months, 2=1 Year
  double _sliderValue = 0.72;

  static const List<String> _tabs = ['30 Days', '6 Months', '1 Year'];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Card 1: Health Trajectory Chart
          _TrajectoryCard(
            selectedTab: _selectedTab,
            tabs: _tabs,
            onTabSelected: (i) => setState(() => _selectedTab = i),
          ),
          const SizedBox(height: 12),
          // Card 2: Lifestyle Scenario Slider
          _SliderCard(
            sliderValue: _sliderValue,
            onChanged: (v) => setState(() => _sliderValue = v),
          ),
        ],
      ),
    );
  }
}

// ─── Card 1: Trajectory ───────────────────────────────────────────────────────

class _TrajectoryCard extends StatelessWidget {
  final int selectedTab;
  final List<String> tabs;
  final ValueChanged<int> onTabSelected;

  const _TrajectoryCard({
    required this.selectedTab,
    required this.tabs,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
          Row(
            children: [
              const Text('Health Trajectory', style: AppTextStyles.cardTitle),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.accentLight,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'ILLUSTRATIVE',
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Tab row
          Row(
            children: List.generate(tabs.length, (i) {
              final bool active = i == selectedTab;
              return GestureDetector(
                onTap: () => onTabSelected(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: EdgeInsets.only(right: i < tabs.length - 1 ? 6 : 0),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: active ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    tabs[i],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),
          // Chart
          SizedBox(
            height: 80,
            child: CustomPaint(
              size: const Size(double.infinity, 80),
              painter: _TrajectoryChatPainter(),
            ),
          ),
          const SizedBox(height: 8),
          // Legend
          Row(
            children: [
              _LegendItem(
                color: AppColors.chartGray,
                dashed: true,
                label: 'Current path',
              ),
              const SizedBox(width: 16),
              _LegendItem(
                color: AppColors.chartRed,
                dashed: false,
                label: 'With your change',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final bool dashed;
  final String label;

  const _LegendItem({
    required this.color,
    required this.dashed,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 20,
          height: 2,
          child: CustomPaint(
            painter: _LineLegendPainter(color: color, dashed: dashed),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _LineLegendPainter extends CustomPainter {
  final Color color;
  final bool dashed;

  const _LineLegendPainter({required this.color, required this.dashed});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    if (dashed) {
      double x = 0;
      while (x < size.width) {
        canvas.drawLine(
          Offset(x, size.height / 2),
          Offset(math.min(x + 4, size.width), size.height / 2),
          paint,
        );
        x += 7;
      }
    } else {
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TrajectoryChatPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Background subtle tint
    final bgPaint = Paint()..color = const Color(0xFFF8F9FA);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, w, h),
        const Radius.circular(8),
      ),
      bgPaint,
    );

    // Dashed gray line (current path — mostly flat with slight decline)
    final grayPaint = Paint()
      ..color = AppColors.chartGray
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final grayPath = Path();
    grayPath.moveTo(0, h * 0.45);
    grayPath.cubicTo(
      w * 0.33, h * 0.47,
      w * 0.66, h * 0.52,
      w, h * 0.58,
    );

    _drawDashedPath(canvas, grayPath, grayPaint);

    // Solid red line (with change — rising curve)
    final redPaint = Paint()
      ..color = AppColors.chartRed
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final redPath = Path();
    redPath.moveTo(0, h * 0.45);
    redPath.cubicTo(
      w * 0.25, h * 0.40,
      w * 0.55, h * 0.20,
      w, h * 0.10,
    );
    canvas.drawPath(redPath, redPaint);

    // Red dot at the end of the red line
    canvas.drawCircle(
      Offset(w, h * 0.10),
      3.5,
      Paint()..color = AppColors.chartRed,
    );
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    const dashLength = 6.0;
    const gapLength = 4.0;
    final metrics = path.computeMetrics();
    for (final metric in metrics) {
      double distance = 0;
      bool drawing = true;
      while (distance < metric.length) {
        final double len = drawing ? dashLength : gapLength;
        if (drawing) {
          canvas.drawPath(
            metric.extractPath(distance, distance + len),
            paint,
          );
        }
        distance += len;
        drawing = !drawing;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─── Card 2: Slider ───────────────────────────────────────────────────────────

class _SliderCard extends StatelessWidget {
  final double sliderValue;
  final ValueChanged<double> onChanged;

  const _SliderCard({required this.sliderValue, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
          Row(
            children: [
              const Text(
                'LIFESTYLE SCENARIO',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                  letterSpacing: 1.2,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.accentLight,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Most days',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Quote text
          const Text(
            '"What if I walked daily?"',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: 10),
          // Slider
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: AppColors.primary,
              inactiveTrackColor: AppColors.accentLight,
              thumbColor: AppColors.primary,
              overlayColor: AppColors.primary.withValues(alpha: 0.12),
              trackHeight: 4,
              thumbShape:
                  const RoundSliderThumbShape(enabledThumbRadius: 10),
            ),
            child: Slider(
              value: sliderValue,
              onChanged: onChanged,
              min: 0,
              max: 1,
            ),
          ),
        ],
      ),
    );
  }
}
