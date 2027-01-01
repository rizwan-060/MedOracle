import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// Full-width 56px stadium CTA button matching `medoracle-common/SKILL.md`.
class PillButton extends StatefulWidget {
  const PillButton({
    super.key,
    required this.label,
    this.onPressed,
    this.route,
    this.enabled = true,
    this.color = AppColors.terracotta,
    this.textColor = AppColors.white,
    this.borderColor,
    this.hardShadow = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final String? route;
  final bool enabled;
  final Color color;
  final Color textColor;
  final Color? borderColor;
  final bool hardShadow;

  @override
  State<PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<PillButton> {
  bool _hovered = false;
  bool _pressed = false;

  void _handleTap(BuildContext context) {
    final VoidCallback? cb = widget.onPressed;
    if (cb != null) {
      cb();
      return;
    }
    final String? r = widget.route;
    if (r != null) {
      context.go(r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool canPress =
        widget.enabled && (widget.onPressed != null || widget.route != null);
    final bool lifted = widget.hardShadow && canPress && (_hovered || _pressed);
    final Color surface = lifted
        ? Color.lerp(widget.color, AppColors.white, 0.07)!
        : widget.color;

    final List<BoxShadow> shadows = widget.hardShadow
        ? <BoxShadow>[
            BoxShadow(
              color: AppColors.onboardingCtaHardShadow,
              offset: Offset(0, _pressed && canPress ? 1 : 5),
            ),
          ]
        : widget.borderColor == null
            ? <BoxShadow>[
                BoxShadow(
                  color: widget.color.withValues(alpha: 0.70),
                  offset: const Offset(0, 10),
                  blurRadius: 20,
                  spreadRadius: -12,
                ),
              ]
            : const <BoxShadow>[];

    final Widget core = Semantics(
      button: true,
      enabled: canPress,
      label: widget.label,
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: MouseRegion(
          onEnter: widget.hardShadow
              ? (_) => setState(() => _hovered = true)
              : null,
          onExit: widget.hardShadow
              ? (_) => setState(() => _hovered = false)
              : null,
          child: GestureDetector(
            onTapDown: canPress ? (_) => setState(() => _pressed = true) : null,
            onTapUp: canPress ? (_) => setState(() => _pressed = false) : null,
            onTapCancel:
                canPress ? () => setState(() => _pressed = false) : null,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: canPress ? () => _handleTap(context) : null,
                customBorder: const StadiumBorder(),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: canPress ? 1 : 0.45,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    transform: Matrix4.translationValues(
                      0,
                      widget.hardShadow && _pressed && canPress ? 4 : 0,
                      0,
                    ),
                    decoration: ShapeDecoration(
                      color: surface,
                      shape: StadiumBorder(
                        side: widget.borderColor != null
                            ? BorderSide(color: widget.borderColor!, width: 1.5)
                            : BorderSide.none,
                      ),
                      shadows: shadows,
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.cta(color: widget.textColor),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (!widget.hardShadow) return core;
    return Padding(padding: const EdgeInsets.only(bottom: 5), child: core);
  }
}
