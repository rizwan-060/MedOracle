// lib/features/onboarding/widgets/screen2_illustration.dart

import 'package:flutter/material.dart';
import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text_styles.dart';

class Screen2Illustration extends StatelessWidget {
  const Screen2Illustration({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Top row: two cards
          Row(
            children: [
              Expanded(
                child: _SurroundingCard(
                  icon: Icons.monitor_heart_outlined,
                  title: 'Symptom Analysis',
                  subtitle: 'What you feel',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SurroundingCard(
                  icon: Icons.description_outlined,
                  title: 'Medical History',
                  subtitle: 'Where you\'ve been',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Center: red circle hub
          Center(
            child: _CenterHub(),
          ),
          const SizedBox(height: 12),
          // Bottom row: two cards
          Row(
            children: [
              Expanded(
                child: _SurroundingCard(
                  icon: Icons.science_outlined,
                  title: 'Lab Analysis',
                  subtitle: 'What tests show',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SurroundingCard(
                  icon: Icons.trending_up_rounded,
                  title: 'Risk Prediction',
                  subtitle: 'What to watch',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CenterHub extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 130,
      height: 80,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.add_rounded, color: Colors.white, size: 28),
          const SizedBox(height: 2),
          const Text(
            'Health Assessment',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: 0.2,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 1),
          const Text(
            'One explained view',
            style: TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w400,
              color: Colors.white70,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _SurroundingCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _SurroundingCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.accentLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: AppColors.primary, size: 18),
          ),
          const SizedBox(height: 8),
          Text(title, style: AppTextStyles.cardTitle),
          const SizedBox(height: 2),
          Text(subtitle, style: AppTextStyles.cardSubtitle),
        ],
      ),
    );
  }
}
