import 'package:flutter/material.dart';

/// Smoothly transitions integer counter values with a subtle directional slide
/// (up when increasing, down when decreasing) and fade.
class AnimatedStatText extends StatefulWidget {
  final int value;
  final String Function(int value)? formatter;
  final TextStyle style;
  final Duration duration;

  const AnimatedStatText({
    super.key,
    required this.value,
    required this.style,
    this.formatter,
    this.duration = const Duration(milliseconds: 190),
  });

  @override
  State<AnimatedStatText> createState() => _AnimatedStatTextState();
}

class _AnimatedStatTextState extends State<AnimatedStatText> {
  int _direction = 1;

  @override
  void didUpdateWidget(covariant AnimatedStatText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _direction = widget.value > oldWidget.value ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.formatter?.call(widget.value) ?? '${widget.value}';

    return ClipRect(
      child: AnimatedSwitcher(
        duration: widget.duration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final isIncoming = child.key == ValueKey<int>(widget.value);
          final startOffset = isIncoming
              ? Offset(0, 0.35 * _direction)
              : Offset(0, -0.35 * _direction);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: startOffset,
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: Text(
          text,
          key: ValueKey<int>(widget.value),
          style: widget.style,
        ),
      ),
    );
  }
}
