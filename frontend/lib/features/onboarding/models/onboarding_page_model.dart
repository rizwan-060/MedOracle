// lib/features/onboarding/models/onboarding_page_model.dart

import 'package:flutter/widgets.dart';

class OnboardingPageModel {
  final String label;
  final String title;
  final String body;
  final Widget illustration;

  const OnboardingPageModel({
    required this.label,
    required this.title,
    required this.body,
    required this.illustration,
  });
}
