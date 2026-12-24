import 'package:flutter/material.dart';

/// Runs [onSwipe] on an upward flick or a short upward drag -- how both mini
/// players open the full one. Fires during the drag, not on release, so it
/// feels immediate.
class SwipeUp extends StatefulWidget {
  final VoidCallback onSwipe;
  final Widget child;

  const SwipeUp({super.key, required this.onSwipe, required this.child});

  @override
  State<SwipeUp> createState() => _SwipeUpState();
}

class _SwipeUpState extends State<SwipeUp> {
  static const _distance = 28.0;
  double _dy = 0;
  bool _fired = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onVerticalDragStart: (_) {
      _dy = 0;
      _fired = false;
    },
    onVerticalDragUpdate: (d) {
      _dy += d.primaryDelta ?? 0;
      if (_fired || _dy > -_distance) return;
      _fired = true;
      widget.onSwipe();
    },
    child: widget.child,
  );
}
