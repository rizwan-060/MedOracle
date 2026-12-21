// lib/features/onboarding/widgets/onboarding_app_bar.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text_styles.dart';
import 'package:medoracle/core/routing/route_names.dart';

class OnboardingAppBar extends StatelessWidget implements PreferredSizeWidget {
  const OnboardingAppBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: AppColors.scaffoldBackground,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      titleSpacing: 20,
      title: Row(
        children: [
          // Red circle with heartbeat icon
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.monitor_heart_outlined,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'MedOracle',
            style: AppTextStyles.appBarTitle,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => context.go(RouteNames.login),
          child: const Text(
            'Skip',
            style: AppTextStyles.skipButton,
          ),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}
