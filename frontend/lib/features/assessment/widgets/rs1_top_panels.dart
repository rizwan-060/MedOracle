import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';

/// Data model for the specialist explanation cards revealed under the coat.
class Rs1SpecialistNote {
  const Rs1SpecialistNote({
    required this.heading,
    required this.reason,
    this.timing,
    this.isPrimary = false,
  });

  final String heading;
  final String reason;
  final String? timing;
  final bool isPrimary;
}

/// Interactive "Doctor to See" white-coat reveal + "How sure we are" ring row.
class Rs1TopRowSection extends StatefulWidget {
  const Rs1TopRowSection({
    super.key,
    required this.confidenceText,
    required this.confidenceFraction,
    required this.coatOpen,
    required this.sureOpen,
    required this.onToggleCoat,
    required this.onToggleSure,
    required this.primaryNote,
    required this.secondaryNote,
    required this.bringWithYou,
    required this.bookLabel,
    this.onBookVisit,
    this.onInspectReasoning,
  });

  final String confidenceText;
  final double confidenceFraction;
  final bool coatOpen;
  final bool sureOpen;
  final VoidCallback onToggleCoat;
  final VoidCallback onToggleSure;
  final Rs1SpecialistNote primaryNote;
  final Rs1SpecialistNote secondaryNote;
  final String bringWithYou;
  final String bookLabel;
  final VoidCallback? onBookVisit;
  final VoidCallback? onInspectReasoning;

  @override
  State<Rs1TopRowSection> createState() => _Rs1TopRowSectionState();
}

class _Rs1TopRowSectionState extends State<Rs1TopRowSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ringController;

  @override
  void initState() {
    super.initState();
    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduced) {
      _ringController.value = 1.0;
    } else if (!_ringController.isCompleted && !_ringController.isAnimating) {
      _ringController.forward();
    }
  }

  @override
  void dispose() {
    _ringController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: _DoctorCoatTrigger(
                open: widget.coatOpen,
                onTap: widget.onToggleCoat,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ConfidenceRingTrigger(
                confidenceText: widget.confidenceText,
                targetFraction: widget.confidenceFraction,
                ringAnimation: _ringController,
                onTap: widget.onToggleSure,
              ),
            ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          child: widget.sureOpen
              ? Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: _ConfidenceBubble(
                    confidenceText: widget.confidenceText,
                    onInspectReasoning: widget.onInspectReasoning,
                  ),
                )
              : const SizedBox.shrink(),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          child: widget.coatOpen
              ? Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: _SpecialistRevealPanel(
                    primaryNote: widget.primaryNote,
                    secondaryNote: widget.secondaryNote,
                    bringWithYou: widget.bringWithYou,
                    bookLabel: widget.bookLabel,
                    onBookVisit: widget.onBookVisit,
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _DoctorCoatTrigger extends StatelessWidget {
  const _DoctorCoatTrigger({
    required this.open,
    required this.onTap,
  });

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: open,
      label: 'Doctor to See',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            children: <Widget>[
              Text(
                'Doctor to See',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.newsreader(
                  size: 20,
                  weight: FontWeight.w700,
                  color: AppColors.ink,
                  height: 26 / 20,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 72,
                child: Center(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: open ? 1.0 : 0.0),
                    duration: const Duration(milliseconds: 550),
                    curve: Curves.easeInOutCubic,
                    builder: (BuildContext context, double split, Widget? _) {
                      return CustomPaint(
                        size: const Size(84, 63),
                        painter: _DoctorCoatPainter(openProgress: split),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                open
                    ? 'These specialists match your result.'
                    : 'Tap the coat to meet your specialists.',
                textAlign: TextAlign.center,
                style: AppText.lexend(
                  size: 13.5,
                  height: 19 / 13.5,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfidenceRingTrigger extends StatelessWidget {
  const _ConfidenceRingTrigger({
    required this.confidenceText,
    required this.targetFraction,
    required this.ringAnimation,
    required this.onTap,
  });

  final String confidenceText;
  final double targetFraction;
  final Animation<double> ringAnimation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'How sure we are: $confidenceText percent. Tap to see why.',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            children: <Widget>[
              Text(
                'How sure we are',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.newsreader(
                  size: 20,
                  weight: FontWeight.w700,
                  color: AppColors.ink,
                  height: 26 / 20,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.authInputSurface,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: AppColors.slate.withValues(alpha: 0.35),
                      blurRadius: 16,
                      spreadRadius: -6,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: AnimatedBuilder(
                  animation: ringAnimation,
                  builder: (BuildContext context, Widget? child) {
                    return CustomPaint(
                      painter: _RingPainter(
                        fraction:
                            (targetFraction * ringAnimation.value).clamp(0, 1),
                      ),
                      child: child,
                    );
                  },
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text(
                          '$confidenceText%',
                          style: AppText.lexend(
                            size: 16,
                            weight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Tap to see why.',
                textAlign: TextAlign.center,
                style: AppText.lexend(
                  size: 13.5,
                  height: 19 / 13.5,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfidenceBubble extends StatelessWidget {
  const _ConfidenceBubble({
    required this.confidenceText,
    this.onInspectReasoning,
  });

  final String confidenceText;
  final VoidCallback? onInspectReasoning;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.pastelMist,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.slate, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'How sure we are',
            style: AppText.lexend(
              size: 15,
              weight: FontWeight.w700,
              color: AppColors.ink,
              height: 20 / 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Our AI analysis is $confidenceText% sure about this result',
            style: AppText.lexend(
              size: 14,
              color: AppColors.ink,
              height: 21 / 14,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'A high level of certainty, but still an estimate and not a diagnosis. A doctor can confirm it.',
            style: AppText.lexend(
              size: 13,
              color: AppColors.ink,
              height: 19 / 13,
            ),
          ),
          if (onInspectReasoning != null) ...<Widget>[
            const SizedBox(height: 10),
            Semantics(
              button: true,
              label: 'See explainable AI reasoning',
              child: InkWell(
                onTap: onInspectReasoning,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.slate),
                  ),
                  child: Text(
                    'See how our AI reached this result',
                    style: AppText.lexend(
                      size: 13,
                      weight: FontWeight.w600,
                      color: AppColors.slateDarkest,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SpecialistRevealPanel extends StatelessWidget {
  const _SpecialistRevealPanel({
    required this.primaryNote,
    required this.secondaryNote,
    required this.bringWithYou,
    required this.bookLabel,
    this.onBookVisit,
  });

  final Rs1SpecialistNote primaryNote;
  final Rs1SpecialistNote secondaryNote;
  final String bringWithYou;
  final String bookLabel;
  final VoidCallback? onBookVisit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SpecialistBox(note: primaryNote, fill: AppColors.pastelSage),
        const SizedBox(height: 10),
        _SpecialistBox(note: secondaryNote, fill: AppColors.pastelSand),
        const SizedBox(height: 14),
        Text.rich(
          TextSpan(
            style: AppText.lexend(
              size: 14,
              height: 21 / 14,
              color: AppColors.ink,
            ),
            children: <InlineSpan>[
              TextSpan(
                text: 'Bring with you: ',
                style: AppText.lexend(
                  size: 14,
                  weight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              TextSpan(text: bringWithYou),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: onBookVisit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.slate,
              foregroundColor: AppColors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              bookLabel,
              style: AppText.lexend(
                size: 14,
                weight: FontWeight.w600,
                color: AppColors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SpecialistBox extends StatelessWidget {
  const _SpecialistBox({required this.note, required this.fill});

  final Rs1SpecialistNote note;
  final Color fill;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            note.heading,
            style: AppText.lexend(
              size: 16,
              weight: FontWeight.w600,
              color: AppColors.ink,
              height: 22 / 16,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            note.reason,
            style: AppText.lexend(
              size: 14,
              color: AppColors.ink,
              height: 21 / 14,
            ),
          ),
          if (note.timing != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              note.timing!,
              style: AppText.lexend(
                size: 14,
                weight: FontWeight.w600,
                color: AppColors.ink,
                height: 20 / 14,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.fraction});

  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double radius = (size.shortestSide / 2) - 6;

    final Paint track = Paint()
      ..color = AppColors.pastelMist
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.5;

    final Paint arc = Paint()
      ..color = AppColors.slate
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.5
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, track);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * fraction,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.fraction != fraction;
}

class _DoctorCoatPainter extends CustomPainter {
  const _DoctorCoatPainter({required this.openProgress});

  final double openProgress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 150);

    final Paint mistFill = Paint()..color = AppColors.pastelMist;
    final Paint coatFill = Paint()..color = AppColors.authInputSurface;
    final Paint lapelFill = Paint()..color = AppColors.cream;
    final Paint slateStroke = Paint()
      ..color = AppColors.slate
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round;
    final Paint pocketStroke = Paint()
      ..color = AppColors.slate
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round;
    final Paint slateFill = Paint()..color = AppColors.slate;

    // Collar V inset behind the two coat halves.
    final Path innerV = Path()
      ..moveTo(100, 30)
      ..lineTo(76, 22)
      ..lineTo(84, 58)
      ..lineTo(100, 80)
      ..lineTo(116, 58)
      ..lineTo(124, 22)
      ..close();
    canvas.drawPath(innerV, mistFill);

    // Left coat half slides outward slightly when opened.
    canvas.save();
    canvas.translate(20, 140);
    canvas.rotate(-openProgress * 0.14);
    canvas.translate(-20 - (openProgress * 22), -140);
    final Path leftBody = Path()
      ..moveTo(100, 30)
      ..lineTo(66, 20)
      ..quadraticBezierTo(44, 26, 30, 46)
      ..lineTo(14, 96)
      ..lineTo(36, 104)
      ..lineTo(42, 80)
      ..lineTo(42, 146)
      ..lineTo(100, 146)
      ..close();
    canvas.drawPath(leftBody, coatFill);
    canvas.drawPath(leftBody, slateStroke);

    final Path leftLapel = Path()
      ..moveTo(100, 30)
      ..lineTo(76, 22)
      ..lineTo(84, 58)
      ..lineTo(100, 80)
      ..close();
    canvas.drawPath(leftLapel, lapelFill);
    canvas.drawPath(leftLapel, slateStroke);
    canvas.drawCircle(const Offset(92, 104), 3, slateFill);
    canvas.drawRect(const Rect.fromLTWH(50, 100, 24, 22), pocketStroke);
    canvas.restore();

    // Right coat half slides opposite side.
    canvas.save();
    canvas.translate(180, 140);
    canvas.rotate(openProgress * 0.14);
    canvas.translate(-180 + (openProgress * 22), -140);
    final Path rightBody = Path()
      ..moveTo(100, 30)
      ..lineTo(134, 20)
      ..quadraticBezierTo(156, 26, 170, 46)
      ..lineTo(186, 96)
      ..lineTo(164, 104)
      ..lineTo(158, 80)
      ..lineTo(158, 146)
      ..lineTo(100, 146)
      ..close();
    canvas.drawPath(rightBody, coatFill);
    canvas.drawPath(rightBody, slateStroke);

    final Path rightLapel = Path()
      ..moveTo(100, 30)
      ..lineTo(124, 22)
      ..lineTo(116, 58)
      ..lineTo(100, 80)
      ..close();
    canvas.drawPath(rightLapel, lapelFill);
    canvas.drawPath(rightLapel, slateStroke);
    canvas.drawCircle(const Offset(108, 104), 3, slateFill);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(128, 64, 24, 15),
        const Radius.circular(3),
      ),
      slateFill,
    );
    canvas.restore();

    // Stethoscope around the collar.
    final Path stethoscope = Path()
      ..moveTo(84, 26)
      ..quadraticBezierTo(72, 70, 100, 84)
      ..quadraticBezierTo(128, 70, 116, 26);
    canvas.drawPath(
      stethoscope,
      Paint()
        ..color = AppColors.slate
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(const Offset(100, 90), 7, coatFill);
    canvas.drawCircle(
      const Offset(100, 90),
      7,
      Paint()
        ..color = AppColors.slate
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DoctorCoatPainter oldDelegate) =>
      oldDelegate.openProgress != openProgress;
}
