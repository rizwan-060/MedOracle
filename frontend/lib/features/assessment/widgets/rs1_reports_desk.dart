import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';

/// Data entry for each specialist tab inside the RS1 report collection desk.
class Rs1SpecialistReport {
  const Rs1SpecialistReport({
    required this.department,
    required this.tint,
    required this.checked,
    required this.takeaway,
    required this.nextStep,
  });

  final String department;
  final Color tint;
  final String checked;
  final String takeaway;
  final String nextStep;
}

/// Interactive "Multiple Reports" shopfront widget matching `RS1_FullReport.dc.html`.
class Rs1ReportsDesk extends StatefulWidget {
  const Rs1ReportsDesk({
    super.key,
    required this.reports,
  });

  final List<Rs1SpecialistReport> reports;

  @override
  State<Rs1ReportsDesk> createState() => _Rs1ReportsDeskState();
}

class _Rs1ReportsDeskState extends State<Rs1ReportsDesk> {
  bool _open = false;
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final List<Rs1SpecialistReport> reports = widget.reports;
    final int safeIndex = _selected.clamp(0, reports.length - 1);
    final Rs1SpecialistReport active = reports[safeIndex];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.pastelSand,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.slate, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            button: true,
            toggled: _open,
            label: 'Multiple Reports',
            child: InkWell(
              onTap: () => setState(() => _open = !_open),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.authInputSurface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.slate, width: 1.5),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        'Multiple Reports',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.newsreader(
                          size: 18,
                          weight: FontWeight.w700,
                          color: AppColors.ink,
                          height: 24 / 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _open ? 'TAP TO CLOSE' : '${reports.length} READY',
                      style: AppText.lexend(
                        size: 12,
                        weight: FontWeight.w600,
                        color: AppColors.ink,
                        spacing: 0.72,
                        height: 16 / 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4),
              topRight: Radius.circular(4),
              bottomLeft: Radius.circular(14),
              bottomRight: Radius.circular(14),
            ),
            child: Container(
              height: 16,
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.slate, width: 1.5),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(4),
                  bottomLeft: Radius.circular(14),
                  bottomRight: Radius.circular(14),
                ),
              ),
              child: CustomPaint(
                painter: _AwningPainter(),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppColors.authInputSurface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.slate, width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              child: !_open
                  ? Semantics(
                      button: true,
                      label: 'Open the report collection window',
                      child: InkWell(
                        onTap: () => setState(() => _open = true),
                        child: SizedBox(
                          height: 78,
                          width: double.infinity,
                          child: CustomPaint(
                            painter: _ShutterPainter(),
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.pastelSand,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'Tap to collect reports',
                                  style: AppText.lexend(
                                    size: 14,
                                    weight: FontWeight.w500,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: <Widget>[
                                for (int i = 0; i < reports.length; i++) ...<Widget>[
                                  if (i > 0) const SizedBox(width: 8),
                                  _ReportTabPill(
                                    label: reports[i].department,
                                    fill: reports[i].tint,
                                    selected: i == safeIndex,
                                    onTap: () => setState(() => _selected = i),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.authInputSurface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.slate,
                                width: 1.5,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'WHAT THIS SPECIALIST CHECKED',
                                  style: AppText.lexend(
                                    size: 11,
                                    weight: FontWeight.w600,
                                    spacing: 1.32,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  active.checked,
                                  style: AppText.lexend(
                                    size: 14,
                                    height: 21 / 14,
                                    color: AppColors.ink,
                                  ),
                                ),
                                Container(
                                  margin:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 14, 16, 14),
                                  decoration: BoxDecoration(
                                    color: active.tint,
                                    borderRadius: BorderRadius.circular(10),
                                    border: const Border(
                                      left: BorderSide(
                                        color: AppColors.slate,
                                        width: 4,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        'KEY TAKEAWAY IN PLAIN ENGLISH',
                                        style: AppText.lexend(
                                          size: 11,
                                          weight: FontWeight.w600,
                                          spacing: 1.32,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        active.takeaway,
                                        style: AppText.newsreader(
                                          size: 18,
                                          weight: FontWeight.w600,
                                          color: AppColors.ink,
                                          height: 25 / 18,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  'RECOMMENDED NEXT STEP',
                                  style: AppText.lexend(
                                    size: 11,
                                    weight: FontWeight.w600,
                                    spacing: 1.32,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  active.nextStep,
                                  style: AppText.lexend(
                                    size: 14,
                                    height: 21 / 14,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          Container(
            height: 14,
            decoration: const BoxDecoration(
              color: AppColors.pastelButter,
              border: Border(
                top: BorderSide(color: AppColors.slate, width: 3),
                bottom: BorderSide(color: AppColors.slate, width: 1.5),
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 8),
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.pastelSand,
              border: Border.all(color: AppColors.slate, width: 1.5),
            ),
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.authInputSurface,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AppColors.slate, width: 1.5),
              ),
              child: Text(
                _open ? 'REPORT COLLECTION · COUNTER 3' : 'COUNTER 3',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.lexend(
                  size: 11,
                  weight: FontWeight.w600,
                  spacing: 1.54,
                  color: AppColors.ink,
                  height: 16 / 11,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportTabPill extends StatelessWidget {
  const _ReportTabPill({
    required this.label,
    required this.fill,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color fill;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.slate : AppColors.authInputSurface,
              width: 2,
            ),
          ),
          child: Text(
            label,
            style: AppText.lexend(
              size: 13,
              weight: FontWeight.w500,
              color: AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _AwningPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const double stripeWidth = 22;
    final Paint light = Paint()..color = AppColors.authInputSurface;
    final Paint butter = Paint()..color = AppColors.pastelButter;

    bool isButter = false;
    for (double x = 0; x < size.width; x += stripeWidth) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, stripeWidth, size.height),
        isButter ? butter : light,
      );
      isButter = !isButter;
    }
  }

  @override
  bool shouldRepaint(covariant _AwningPainter oldDelegate) => false;
}

class _ShutterPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = AppColors.pastelSand,
    );
    final Paint slatLine = Paint()
      ..color = AppColors.slate
      ..strokeWidth = 1;
    for (double y = 10; y < size.height; y += 11) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), slatLine);
    }
  }

  @override
  bool shouldRepaint(covariant _ShutterPainter oldDelegate) => false;
}
