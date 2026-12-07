import 'dart:math' as math;

import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:flutter/widgets.dart';

/// Triggers horizontal shake impulses on a [ShakeBox].
class ShakeController extends ChangeNotifier {
  int _nonce = 0;
  int _stopNonce = 0;

  int get nonce => _nonce;
  int get stopNonce => _stopNonce;

  /// Starts a shake impulse.
  void shake() {
    _nonce++;
    notifyListeners();
  }

  /// Cancels any in-flight shake immediately.
  void stop() {
    _stopNonce++;
    notifyListeners();
  }
}

/// Applies a damped horizontal sinusoidal shake whenever [controller] triggers.
///
/// Under reduced motion, the shake collapses to a no-op.
class ShakeBox extends StatefulWidget {
  const ShakeBox({
    super.key,
    required this.controller,
    required this.child,
    this.amplitude = 10.0,
    this.oscillations = 3.0,
    this.duration = AppMotion.durationMedium,
  });

  final ShakeController controller;
  final Widget child;
  final double amplitude;
  final double oscillations;
  final Duration duration;

  @override
  State<ShakeBox> createState() => _ShakeBoxState();
}

class _ShakeBoxState extends State<ShakeBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animator;
  int _lastNonce = 0;
  int _lastStopNonce = 0;

  @override
  void initState() {
    super.initState();
    _animator = AnimationController(vsync: this, duration: widget.duration);
    _lastNonce = widget.controller.nonce;
    _lastStopNonce = widget.controller.stopNonce;
    widget.controller.addListener(_onShake);
  }

  @override
  void didUpdateWidget(ShakeBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onShake);
      _lastNonce = widget.controller.nonce;
      _lastStopNonce = widget.controller.stopNonce;
      widget.controller.addListener(_onShake);
    }
    if (oldWidget.duration != widget.duration) {
      _animator.duration = widget.duration;
    }
  }

  void _onShake() {
    if (!mounted) return;
    if (widget.controller.stopNonce != _lastStopNonce) {
      _lastStopNonce = widget.controller.stopNonce;
      _animator.stop();
      _animator.value = 0.0;
    }
    if (widget.controller.nonce == _lastNonce) return;
    _lastNonce = widget.controller.nonce;
    if (context.reducedMotion) return;
    _animator.forward(from: 0);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onShake);
    _animator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animator,
      child: widget.child,
      builder: (context, child) {
        final t = _animator.value;
        final dx = _animator.isAnimating
            ? math.sin(t * math.pi * 2 * widget.oscillations) *
                  (1.0 - t) *
                  widget.amplitude
            : 0.0;
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}
