// lib/features/onboarding/widgets/onboarding_nav_bar.dart

import 'package:flutter/material.dart';
import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text_styles.dart';
import 'onboarding_progress_dots.dart';

class OnboardingNavBar extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final bool isLastPage;

  const OnboardingNavBar({
    super.key,
    required this.currentPage,
    required this.totalPages,
    this.onBack,
    required this.onNext,
    this.isLastPage = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Row(
        children: [
          // Progress dots on the left
          OnboardingProgressDots(
            currentPage: currentPage,
            totalPages: totalPages,
          ),
          const Spacer(),
          // Back button (not shown on first page)
          if (onBack != null) ...[
            _BackButton(onPressed: onBack!),
            const SizedBox(width: 12),
          ],
          // Next / Get Started button
          _NextButton(
            label: isLastPage ? 'Get Started' : 'Next',
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _BackButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border, width: 1.5),
          color: AppColors.cardBackground,
        ),
        child: const Icon(
          Icons.chevron_left_rounded,
          color: AppColors.textSecondary,
          size: 24,
        ),
      ),
    );
  }
}

class _NextButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _NextButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppTextStyles.buttonLarge),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
