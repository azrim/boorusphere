import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:flutter/widgets.dart';

/// Adds a subtle spring press-scale to an interactive control without interfering
/// with child gesture recognizers or ink splashes.
class TactilePress extends StatefulWidget {
  const TactilePress({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = AppMotion.pressScale,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;

  @override
  State<TactilePress> createState() => _TactilePressState();
}

class _TactilePressState extends State<TactilePress> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = context.reducedMotion;
    final active = widget.enabled && !reduced;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: active ? (_) => _setPressed(true) : null,
      onPointerUp: active ? (_) => _setPressed(false) : null,
      onPointerCancel: active ? (_) => _setPressed(false) : null,
      child: AnimatedScale(
        scale: active && _pressed ? widget.pressedScale : 1.0,
        duration: context.motionDuration(AppMotion.durationMicro),
        curve: _pressed ? AppMotion.curveEnter : AppMotion.curveSpringPop,
        child: widget.child,
      ),
    );
  }
}
