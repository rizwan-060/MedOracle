import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';

/// Front body outline with tappable location pills for AS3.
class SymptomBodyMap extends StatelessWidget {
  const SymptomBodyMap({
    super.key,
    required this.selected,
    required this.onToggle,
  });

  static const double areaHeight = 210;
  static const List<String> locations = <String>[
    'Neck',
    'Arm',
    'Head',
    'Chest',
    'Abdomen',
  ];

  final List<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: areaHeight,
      child: Stack(
        children: <Widget>[
          Center(
            child: CustomPaint(
              size: const Size(342, areaHeight),
              painter: const _BodyOutlinePainter(),
            ),
          ),
          _PinPill(
            label: 'Head',
            selected: selected.contains('Head'),
            top: 14,
            right: 0,
            onTap: () => onToggle('Head'),
          ),
          _PinPill(
            label: 'Neck',
            selected: selected.contains('Neck'),
            top: 48,
            left: 0,
            onTap: () => onToggle('Neck'),
          ),
          _PinPill(
            label: 'Chest',
            selected: selected.contains('Chest'),
            top: 86,
            right: 0,
            onTap: () => onToggle('Chest'),
          ),
          _PinPill(
            label: 'Arm',
            selected: selected.contains('Arm'),
            top: 110,
            left: 8,
            onTap: () => onToggle('Arm'),
          ),
          _PinPill(
            label: 'Abdomen',
            selected: selected.contains('Abdomen'),
            top: 154,
            right: 0,
            onTap: () => onToggle('Abdomen'),
          ),
        ],
      ),
    );
  }
}

class _PinPill extends StatelessWidget {
  const _PinPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.left,
    this.right,
    this.top = 0,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double? left;
  final double? right;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 84,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryAccent : AppColors.cardSurface,
            borderRadius: BorderRadius.circular(999),
            border: selected
                ? null
                : Border.all(
                    color: AppColors.headerText.withValues(alpha: 0.30),
                  ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.place,
                  size: 14,
                  color: selected
                      ? AppColors.cardSurface
                      : AppColors.headerText,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  maxLines: 1,
                  style: AppText.lexend(
                    size: 12.5,
                    weight: FontWeight.w500,
                    color: selected ? AppColors.cardSurface : AppColors.headerText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BodyOutlinePainter extends CustomPainter {
  const _BodyOutlinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = AppColors.headerText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final double cx = size.width / 2;

    canvas.drawCircle(Offset(cx, 16), 10, paint);
    canvas.drawLine(Offset(cx - 5, 27), Offset(cx - 5, 37), paint);
    canvas.drawLine(Offset(cx + 5, 27), Offset(cx + 5, 37), paint);

    final Path torso = Path()
      ..moveTo(cx - 5, 37)
      ..quadraticBezierTo(cx - 28, 39, cx - 40, 51)
      ..lineTo(cx - 31, 112)
      ..quadraticBezierTo(cx - 27, 130, cx - 18, 134)
      ..lineTo(cx + 18, 134)
      ..quadraticBezierTo(cx + 27, 130, cx + 31, 112)
      ..lineTo(cx + 40, 51)
      ..quadraticBezierTo(cx + 28, 39, cx + 5, 37);
    canvas.drawPath(torso, paint);

    final Path leftArm = Path()
      ..moveTo(cx - 40, 51)
      ..lineTo(cx - 57, 85)
      ..lineTo(cx - 66, 126);
    canvas.drawPath(leftArm, paint);

    final Path rightArm = Path()
      ..moveTo(cx + 40, 51)
      ..lineTo(cx + 57, 85)
      ..lineTo(cx + 66, 126);
    canvas.drawPath(rightArm, paint);

    canvas.drawLine(
      Offset(cx - 18, 134),
      Offset(cx - 22, 196),
      paint,
    );
    canvas.drawLine(
      Offset(cx + 18, 134),
      Offset(cx + 22, 196),
      paint,
    );
    canvas.drawLine(Offset(cx - 32, 196), Offset(cx - 12, 196), paint);
    canvas.drawLine(Offset(cx + 12, 196), Offset(cx + 32, 196), paint);

    canvas.drawLine(Offset(cx - 20, 72), Offset(cx + 20, 72), paint);
    canvas.drawLine(Offset(cx - 18, 104), Offset(cx + 18, 104), paint);
  }

  @override
  bool shouldRepaint(covariant _BodyOutlinePainter oldDelegate) => false;
}
