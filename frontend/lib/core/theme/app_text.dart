import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Shared typography helpers matching `medoracle-common/SKILL.md`.
///
/// Uses only:
/// - `Lexend` for all UI copy, labels, subtitles, and buttons.
/// - `Newsreader` (w700) for header titles and display headings.
/// - `Plus Jakarta Sans` for Assessment 2A/2B and Doctor Recommendation cards.
abstract final class AppText {
  static const TextHeightBehavior compactHeight = TextHeightBehavior(
    applyHeightToFirstAscent: false,
    applyHeightToLastDescent: false,
  );

  static StrutStyle strut(double size, double height) => StrutStyle(
        fontSize: size,
        height: height,
        forceStrutHeight: true,
      );

  static TextStyle lexend({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.ink,
    double? height,
    double? spacing,
  }) =>
      GoogleFonts.lexend(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: spacing,
      );

  static TextStyle newsreader({
    double size = 24,
    FontWeight weight = FontWeight.w700,
    Color color = AppColors.ink,
    double? height,
    double? spacing,
    FontStyle fontStyle = FontStyle.normal,
  }) =>
      GoogleFonts.newsreader(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: spacing,
        fontStyle: fontStyle,
      );

  static TextStyle jakarta({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.ink,
    double? height,
    double? spacing,
  }) =>
      TextStyle(
        fontFamily: 'Plus Jakarta Sans',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: spacing,
      );

  static TextStyle headerTitle() => newsreader(
        size: 24,
        weight: FontWeight.w700,
        color: AppColors.white,
        height: 28 / 24,
      );

  static TextStyle headerSubtitle() => lexend(
        size: 14,
        weight: FontWeight.w400,
        color: AppColors.headerSubtitle,
        height: 20 / 14,
      );

  static TextStyle body({
    Color color = AppColors.ink,
    FontWeight weight = FontWeight.w400,
  }) =>
      lexend(
        size: 14,
        weight: weight,
        color: color,
        height: 20 / 14,
      );

  static TextStyle cta({Color color = AppColors.white}) => lexend(
        size: 16,
        weight: FontWeight.w700,
        color: color,
        height: 20 / 16,
      );

  static TextStyle footerBack({Color color = AppColors.lineBlue}) => lexend(
        size: 14,
        weight: FontWeight.w700,
        color: color,
      );

  static TextStyle footerNext({Color color = AppColors.white}) => lexend(
        size: 14,
        weight: FontWeight.w700,
        color: color,
      );
}
