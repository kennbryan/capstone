import 'package:flutter/material.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';

/// Fades and lifts its child into place once, when first shown. A list of
/// sections passes increasing [index] values so they arrive one after
/// another. Shown at once under reduce motion.
class FadeSlideIn extends StatefulWidget {
  const new({required this.child, this.index = 0, super.key});

  final Widget child;

  /// Position in the sequence; each step waits a little longer.
  final int index;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  static const _step = 70;
  static const _run = 520;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _run + widget.index * _step),
  );

  // One controller per item: the delay is the leading part of its run, so
  // no timers are left pending.
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      widget.index * _step / (_run + widget.index * _step),
      1,
      curve: AppDurations.curve,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.06),
        end: Offset.zero,
      ).animate(_curve),
      child: widget.child,
    ),
  );
}
