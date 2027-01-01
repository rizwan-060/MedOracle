import 'dart:ui' show ImageFilter;

import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';

/// Backward-compatible alias for [Sp1SplashScreen].
typedef SplashScreen = Sp1SplashScreen;

/// SP1 — Welcome Splash Screen.
///
/// Matches `design_refs/SP1_Splash.dc.html` with a warm cream base, four
/// soft blurred colour patches, a frosted glass card displaying the MedOracle
/// wordmark and tagline, a loading indicator, and a bottom disclaimer.
/// Tapping anywhere continues to the first onboarding screen.
class Sp1SplashScreen extends StatefulWidget {
  const Sp1SplashScreen({
    super.key,
    this.onContinue,
  });

  static const String routePath = RouteNames.splash;

  /// Invoked when the user taps to continue. Defaults to `/onboarding/welcome`.
  final VoidCallback? onContinue;

  @override
  State<Sp1SplashScreen> createState() => _Sp1SplashScreenState();
}

class _Sp1SplashScreenState extends State<Sp1SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _entranceDuration = Duration(milliseconds: 850);

  late final AnimationController _controller;
  late final Animation<double> _cardOpacity;
  late final Animation<double> _cardScale;
  late final Animation<double> _textOpacity;
  late final Animation<double> _barProgress;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _entranceDuration,
    );
    _cardOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
    );
    _cardScale = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.65, curve: Cubic(0.34, 1.3, 0.5, 1)),
      ),
    );
    _textOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.25, 0.85, curve: Curves.easeOut),
    );
    _barProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.35, 1.0, curve: Cubic(0.45, 0.05, 0.25, 1)),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduced) {
      _controller.value = 1.0;
    } else if (!_controller.isCompleted && !_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleContinue() {
    final VoidCallback? cb = widget.onContinue;
    if (cb != null) {
      cb();
      return;
    }
    context.go(RouteNames.onboardingWelcome);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'MedOracle. Tap to continue',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleContinue,
        child: Scaffold(
          backgroundColor: AppColors.canvasBackground,
          body: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              const _SplashBackdrop(),
              SafeArea(
                child: Column(
                  children: <Widget>[
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (BuildContext context, Widget? child) {
                          return Opacity(
                            opacity: _cardOpacity.value,
                            child: Transform.scale(
                              scale: _cardScale.value,
                              child: child,
                            ),
                          );
                        },
                        child: _SplashGlassCard(
                          textOpacity: _textOpacity,
                          barProgress: _barProgress,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 34),
                      child: Text(
                        'Decision support only \u00B7 not a diagnosis',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.lexend(
                          fontSize: 12,
                          height: 18 / 12,
                          fontWeight: FontWeight.w400,
                          color: AppColors.rs2HabitMutedIdle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SplashBackdrop extends StatelessWidget {
  const _SplashBackdrop();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final double height = constraints.maxHeight;
        final double wScale = width / 390.0;
        final double hScale = height / 844.0;

        return ClipRect(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 46, sigmaY: 46),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Positioned(
                  left: -60 * wScale,
                  top: 150 * hScale,
                  child: _Patch(
                    size: 260,
                    color: AppColors.splashBlobMist.withValues(alpha: 0.8),
                  ),
                ),
                Positioned(
                  right: -70 * wScale,
                  top: 300 * hScale,
                  child: _Patch(
                    size: 240,
                    color: AppColors.splashBlobPeach.withValues(alpha: 0.85),
                  ),
                ),
                Positioned(
                  left: 60 * wScale,
                  top: 470 * hScale,
                  child: _Patch(
                    size: 230,
                    color: AppColors.splashBlobSage.withValues(alpha: 0.8),
                  ),
                ),
                Positioned(
                  right: 30 * wScale,
                  top: 520 * hScale,
                  child: _Patch(
                    size: 110,
                    color: AppColors.splashBlobTerracotta.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Patch extends StatelessWidget {
  const _Patch({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
      ),
    );
  }
}

class _SplashGlassCard extends StatelessWidget {
  const _SplashGlassCard({
    required this.textOpacity,
    required this.barProgress,
  });

  final Animation<double> textOpacity;
  final Animation<double> barProgress;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 208),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: AppColors.splashCardShadow,
            blurRadius: 44,
            spreadRadius: -26,
            offset: Offset(0, 28),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: Container(
            padding: const EdgeInsets.fromLTRB(30, 44, 30, 32),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: AppColors.splashCardBorder),
              gradient: const LinearGradient(
                begin: Alignment(-0.5, -0.87),
                end: Alignment(0.5, 0.87),
                colors: <Color>[
                  AppColors.splashCardTop,
                  AppColors.splashCardBottom,
                ],
              ),
            ),
            child: FadeTransition(
              opacity: textOpacity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text.rich(
                    TextSpan(
                      children: <InlineSpan>[
                        TextSpan(
                          text: 'Med',
                          style: GoogleFonts.newsreader(
                            fontSize: 48,
                            height: 54 / 48,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.48,
                            color: AppColors.intakeSlateDark,
                          ),
                        ),
                        TextSpan(
                          text: 'Oracle',
                          style: GoogleFonts.newsreader(
                            fontSize: 48,
                            height: 54 / 48,
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w500,
                            letterSpacing: -0.48,
                            color: AppColors.terracottaAccent,
                          ),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Understand your health, one clear step at a time.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.lexend(
                      fontSize: 15,
                      height: 23 / 15,
                      fontWeight: FontWeight.w400,
                      color: AppColors.intakeSlateDark,
                    ),
                  ),
                  const SizedBox(height: 18),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: Container(
                      width: 72,
                      height: 5,
                      color: AppColors.splashTrack,
                      alignment: Alignment.centerLeft,
                      child: AnimatedBuilder(
                        animation: barProgress,
                        builder: (BuildContext context, Widget? child) {
                          return FractionallySizedBox(
                            widthFactor: barProgress.value.clamp(0.0, 1.0),
                            heightFactor: 1.0,
                            child: child,
                          );
                        },
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.headerBg,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
