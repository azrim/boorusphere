import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:flutter/gestures.dart';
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
  int? _activePointer;
  Offset? _downPosition;
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  void _clearPointer() {
    _activePointer = null;
    _downPosition = null;
    _setPressed(false);
  }

  @override
  void didUpdateWidget(TactilePress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && (_pressed || _activePointer != null)) {
      _clearPointer();
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_activePointer != null) return;
    _activePointer = event.pointer;
    _downPosition = event.position;
    _setPressed(true);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    final down = _downPosition;
    if (down != null && (event.position - down).distance > kTouchSlop) {
      _clearPointer();
    }
  }

  void _onPointerEnd(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    _clearPointer();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = context.reducedMotion;
    final active = widget.enabled && !reduced;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: active ? _onPointerDown : null,
      onPointerMove: active ? _onPointerMove : null,
      onPointerUp: active ? _onPointerEnd : null,
      onPointerCancel: active ? _onPointerEnd : null,
      child: AnimatedScale(
        scale: active && _pressed ? widget.pressedScale : 1.0,
        duration: context.motionDuration(
          _pressed ? AppMotion.durationPress : AppMotion.durationMicro,
        ),
        curve: _pressed ? AppMotion.curveEnter : AppMotion.curveSpringPop,
        child: widget.child,
      ),
    );
  }
}
