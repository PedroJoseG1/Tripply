import 'package:flutter/material.dart';

/// Soft staggered entrance for cards and sections.
///
/// The animation is driven by a single finite controller (delay included in
/// its duration), so it settles quickly and plays nicely with tests and
/// reduced-motion settings.
class TripplyReveal extends StatefulWidget {
  const TripplyReveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 420),
    this.rise = 16,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double rise;

  @override
  State<TripplyReveal> createState() => _TripplyRevealState();
}

class _TripplyRevealState extends State<TripplyReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    final total = widget.delay + widget.duration;
    _controller = AnimationController(vsync: this, duration: total);
    final begin = total.inMicroseconds == 0
        ? 0.0
        : widget.delay.inMicroseconds / total.inMicroseconds;
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Interval(begin, 1, curve: Curves.easeOutCubic),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return widget.child;
    return AnimatedBuilder(
      animation: _animation,
      child: widget.child,
      builder: (context, child) {
        final t = _animation.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * widget.rise),
            child: child,
          ),
        );
      },
    );
  }
}
