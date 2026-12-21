// lib/features/onboarding/widgets/screen1_illustration.dart

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text_styles.dart';

class Screen1Illustration extends StatelessWidget {
  const Screen1Illustration({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Central human figure
          const _HumanFigure(),

          // Top-left card: Early signals
          Positioned(
            top: 12,
            left: 16,
            child: _FloatingCard(
              icon: Icons.favorite_border_rounded,
              label: 'Early signals',
            ),
          ),

          // Top-right card: Clear insights
          Positioned(
            top: 12,
            right: 16,
            child: _FloatingCard(
              icon: Icons.notifications_none_rounded,
              label: 'Clear insights',
            ),
          ),

          // Bottom card: Private by design
          Positioned(
            bottom: 16,
            child: _FloatingCard(
              icon: Icons.shield_outlined,
              label: 'Private by design',
            ),
          ),
        ],
      ),
    );
  }
}

class _HumanFigure extends StatelessWidget {
  const _HumanFigure();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      height: 200,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          // Head
          Positioned(
            top: 0,
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.accentRose,
                shape: BoxShape.circle,
              ),
            ),
          ),
          // Body
          Positioned(
            top: 46,
            child: Container(
              width: 60,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.accentRose,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          // Red chest dot
          Positioned(
            top: 66,
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
            ),
          ),
          // Dashed horizontal line through midsection
          Positioned(
            top: 95,
            left: 0,
            right: 0,
            child: CustomPaint(
              size: const Size(120, 4),
              painter: _DashedLinePainter(),
            ),
          ),
          // ECG wave below line
          Positioned(
            top: 105,
            left: 0,
            right: 0,
            child: CustomPaint(
              size: const Size(120, 28),
              painter: _EcgWavePainter(),
            ),
          ),
          // Legs (left)
          Positioned(
            top: 132,
            left: 22,
            child: Container(
              width: 20,
              height: 50,
              decoration: BoxDecoration(
                color: AppColors.accentRose,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          // Legs (right)
          Positioned(
            top: 132,
            right: 22,
            child: Container(
              width: 20,
              height: 50,
              decoration: BoxDecoration(
                color: AppColors.accentRose,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.5)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    const dashWidth = 6.0;
    const dashSpace = 4.0;
    double startX = 0;
    while (startX < size.width) {
      canvas.drawLine(
        Offset(startX, 0),
        Offset(math.min(startX + dashWidth, size.width), 0),
        paint,
      );
      startX += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _EcgWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    path.moveTo(0, size.height * 0.5);
    path.lineTo(size.width * 0.15, size.height * 0.5);
    path.lineTo(size.width * 0.25, size.height * 0.1);
    path.lineTo(size.width * 0.32, size.height * 0.9);
    path.lineTo(size.width * 0.4, size.height * 0.5);
    path.lineTo(size.width * 0.55, size.height * 0.5);
    path.lineTo(size.width * 0.65, size.height * 0.2);
    path.lineTo(size.width * 0.72, size.height * 0.8);
    path.lineTo(size.width * 0.8, size.height * 0.5);
    path.lineTo(size.width, size.height * 0.5);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FloatingCard extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FloatingCard({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.primary, size: 18),
          const SizedBox(width: 8),
          Text(label, style: AppTextStyles.cardTitle),
        ],
      ),
    );
  }
}
