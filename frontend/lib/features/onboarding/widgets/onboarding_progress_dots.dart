// lib/features/onboarding/widgets/onboarding_progress_dots.dart

import 'package:flutter/material.dart';
import 'package:medoracle/core/theme/app_colors.dart';

class OnboardingProgressDots extends StatelessWidget {
  final int currentPage;
  final int totalPages;

  const OnboardingProgressDots({
    super.key,
    required this.currentPage,
    required this.totalPages,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(totalPages, (index) {
        final bool isActive = index == currentPage;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: isActive ? 24 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: isActive ? AppColors.primary : AppColors.grayDot,
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}
