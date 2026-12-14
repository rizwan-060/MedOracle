import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import 'review_card_shell.dart';

class ReviewDeckData {
  const ReviewDeckData({
    required this.title,
    required this.subtitle,
    required this.tabLabel,
    required this.body,
    required this.onEdit,
  });

  final String title;
  final String subtitle;
  final String tabLabel;
  final Widget body;
  final VoidCallback onEdit;
}

/// Swipeable stack with two smaller cards peeking behind the front card.
class ReviewDeck extends StatefulWidget {
  const ReviewDeck({
    super.key,
    required this.cards,
    required this.index,
    required this.onNext,
    required this.onPrevious,
  });

  final List<ReviewDeckData> cards;
  final int index;
  final VoidCallback onNext;
  final VoidCallback onPrevious;

  @override
  State<ReviewDeck> createState() => _ReviewDeckState();
}

class _ReviewDeckState extends State<ReviewDeck> {
  double _dragDx = 0;

  @override
  Widget build(BuildContext context) {
    final ReviewDeckData front = widget.cards[widget.index];

    return SizedBox(
      width: 350,
      height: 500,
      child: Stack(
        alignment: Alignment.topCenter,
        children: <Widget>[
          for (int offset = 2; offset >= 1; offset--)
            if (widget.index + offset < widget.cards.length)
              Positioned(
                top: offset * 10,
                child: IgnorePointer(
                  child: Transform.scale(
                    scale: offset == 1 ? 342 / 350 : 326 / 350,
                    alignment: Alignment.topCenter,
                    child: _card(widget.cards[widget.index + offset]),
                  ),
                ),
              ),
          Positioned(
            top: 0,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (_) {
                setState(() => _dragDx = 0);
              },
              onHorizontalDragUpdate: (DragUpdateDetails details) {
                setState(() {
                  _dragDx = (_dragDx + details.delta.dx).clamp(-90.0, 90.0);
                });
              },
              onHorizontalDragEnd: (DragEndDetails details) {
                final double delta = _dragDx;
                setState(() => _dragDx = 0);
                if (delta.abs() <= 60) return;
                if (delta < 0) {
                  widget.onNext();
                } else {
                  widget.onPrevious();
                }
              },
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                switchInCurve: Curves.elasticOut,
                switchOutCurve: Curves.easeOut,
                transitionBuilder: (Widget child, Animation<double> animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Transform.translate(
                  key: ValueKey<int>(widget.index),
                  offset: Offset(_dragDx, 0),
                  child: _card(front),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(ReviewDeckData data) => ReviewCardShell(
        title: data.title,
        subtitle: data.subtitle,
        tabLabel: data.tabLabel,
        onEdit: data.onEdit,
        body: data.body,
      );
}

class ReviewDeckControls extends StatelessWidget {
  const ReviewDeckControls({
    super.key,
    required this.index,
    required this.count,
    required this.onPrevious,
    required this.onNext,
    required this.onDotTap,
  });

  final int index;
  final int count;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<int> onDotTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Opacity(
            opacity: index == 0 ? 0.50 : 1,
            child: _ArrowButton(
              icon: Icons.arrow_back_ios_new,
              onTap: onPrevious,
            ),
          ),
          const SizedBox(width: 32),
          Row(
            children: <Widget>[
              for (int i = 0; i < count; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onDotTap(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: i == index ? 24 : 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: i == index
                          ? AppColors.headerText
                          : AppColors.headerText.withValues(alpha: 0.30),
                      borderRadius: i == index
                          ? BorderRadius.circular(999)
                          : BorderRadius.circular(999),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(width: 32),
          _ArrowButton(icon: Icons.arrow_forward_ios, onTap: onNext),
        ],
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          shape: BoxShape.circle,
          border: Border.all(
            color: AppColors.headerText.withValues(alpha: 0.35),
          ),
        ),
        child: Icon(icon, size: 16, color: AppColors.headerText),
      ),
    );
  }
}
