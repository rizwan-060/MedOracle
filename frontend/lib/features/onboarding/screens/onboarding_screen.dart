// lib/features/onboarding/screens/onboarding_screen.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:medoracle/core/theme/app_colors.dart';
import 'package:medoracle/core/theme/app_text_styles.dart';
import 'package:medoracle/core/routing/route_names.dart';
import 'package:medoracle/features/onboarding/models/onboarding_page_model.dart';
import 'package:medoracle/features/onboarding/widgets/onboarding_app_bar.dart';
import 'package:medoracle/features/onboarding/widgets/onboarding_nav_bar.dart';
import 'package:medoracle/features/onboarding/widgets/screen1_illustration.dart';
import 'package:medoracle/features/onboarding/widgets/screen2_illustration.dart';
import 'package:medoracle/features/onboarding/widgets/screen3_illustration.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  static const String _onboardingKey = 'onboarding_complete';

  late final List<OnboardingPageModel> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      OnboardingPageModel(
        label: 'WELCOME',
        title: 'Understand Your Health, Earlier',
        body:
            'Bring your symptoms, history and lab results together, and turn scattered health information into insights you can actually understand.',
        illustration: const Screen1Illustration(),
      ),
      OnboardingPageModel(
        label: 'A COMPLETE PICTURE',
        title: 'Many Perspectives. One Clear View.',
        body:
            'Four focused analyses review your information side by side, then come together in a single assessment that explains its reasoning.',
        illustration: const Screen2Illustration(),
      ),
      OnboardingPageModel(
        label: 'LOOK AHEAD',
        title: 'Explore What Your Choices Could Change',
        body:
            'See how your health may trend over time, and try simple lifestyle changes to explore how that path could shift.',
        illustration: const Screen3Illustration(),
      ),
    ];
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToNext() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    } else {
      _completeOnboarding();
    }
  }

  void _goBack() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingKey, true);
    if (mounted) {
      context.go(RouteNames.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: const OnboardingAppBar(),
      body: Stack(
        children: [
          // Subtle radial gradient glow at the top
          Positioned(
            top: -60,
            left: 0,
            right: 0,
            child: Container(
              height: 280,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.topCenter,
                  radius: 0.8,
                  colors: [
                    AppColors.accentLight.withValues(alpha: 0.45),
                    AppColors.scaffoldBackground.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          // Page content
          Column(
            children: [
              // Illustration area (~45% of remaining height)
              Expanded(
                flex: 45,
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _pages.length,
                  onPageChanged: (i) => setState(() => _currentPage = i),
                  physics: const BouncingScrollPhysics(),
                  itemBuilder: (context, index) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 16),
                      child: _pages[index].illustration,
                    );
                  },
                ),
              ),
              // Text section (~55%)
              Expanded(
                flex: 55,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    transitionBuilder: (child, animation) {
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.08),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      );
                    },
                    child: _PageTextContent(
                      key: ValueKey(_currentPage),
                      page: _pages[_currentPage],
                      isLastPage: _currentPage == _pages.length - 1,
                    ),
                  ),
                ),
              ),
              // Nav bar
              OnboardingNavBar(
                currentPage: _currentPage,
                totalPages: _pages.length,
                onBack: _currentPage > 0 ? _goBack : null,
                onNext: _goToNext,
                isLastPage: _currentPage == _pages.length - 1,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PageTextContent extends StatelessWidget {
  final OnboardingPageModel page;
  final bool isLastPage;

  const _PageTextContent({
    super.key,
    required this.page,
    required this.isLastPage,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Label
        Text(
          page.label,
          style: AppTextStyles.labelUppercase,
        ),
        const SizedBox(height: 10),
        // Title
        Text(
          page.title,
          style: AppTextStyles.displayLarge,
        ),
        const SizedBox(height: 14),
        // Body
        Text(
          page.body,
          style: AppTextStyles.bodyLarge,
        ),
        // Disclaimer on last page
        if (isLastPage) ...[
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Health projections are estimates for exploration only. They are not a diagnosis and do not replace advice from a qualified medical professional.',
                  style: AppTextStyles.disclaimer,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
