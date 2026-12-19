import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/media_glass.dart';
import 'package:flutter/widgets.dart';

/// Direction a chrome element slides towards when hiding.
enum ChromeHidingDirection { toStart, toTop, toEnd, toBottom, none }

/// Unified entrance and exit transition for overlay chrome and transient UI.
///
/// Arriving chrome uses a fluid spring slide/scale paired with a bounded
/// opacity curve; departing chrome exits briskly. When hidden, both pointers
/// and semantics are gated off so invisible controls cannot be tapped or read.
/// Under reduced motion, translation and scale collapse while a short opacity
/// fade remains to signal the state change.
class ChromeVisibility extends StatefulWidget {
  const ChromeVisibility({
    super.key,
    required this.visible,
    required this.child,
    this.direction = ChromeHidingDirection.toBottom,
    this.scale = false,
    this.travelFraction = 1.0,
    this.enterDuration = AppMotion.durationMedium,
    this.exitDuration = AppMotion.durationMicro,
    this.glass = false,
  });

  final bool visible;
  final Widget child;
  final ChromeHidingDirection direction;

  /// When true, applies a subtle scale (`0.90 -> 1.0`) alongside the fade.
  final bool scale;

  /// Multiplier on the directional slide offset (e.g. `1.0` for full bar
  /// slide-out, `0.25` for a small floating chip or button).
  final double travelFraction;

  final Duration enterDuration;
  final Duration exitDuration;

  /// Whether everything [child] paints sits on glass panes. Glass fades
  /// through a [GlassOpacity] scope, since an opacity layer would hide the
  /// screen from its blur until the fade ended; anything painted outside a
  /// pane would not fade.
  final bool glass;

  @override
  State<ChromeVisibility> createState() => _ChromeVisibilityState();
}

class _ChromeVisibilityState extends State<ChromeVisibility>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _opacity;
  late final CurvedAnimation _spatial;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      value: widget.visible ? 1.0 : 0.0,
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.curveEnter,
      reverseCurve: AppMotion.curveExit,
    );
    _spatial = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.curveSpringSoft,
      reverseCurve: AppMotion.curveExit,
    );
  }

  @override
  void didUpdateWidget(ChromeVisibility oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) return;
    _animate();
  }

  void _animate() {
    final reduced = context.reducedMotion;
    if (widget.visible) {
      _controller.duration = reduced
          ? AppMotion.durationFade
          : widget.enterDuration;
      _controller.forward();
    } else {
      _controller.duration = reduced
          ? AppMotion.durationFade
          : widget.exitDuration;
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _opacity.dispose();
    _spatial.dispose();
    _controller.dispose();
    super.dispose();
  }

  Offset _hiddenOffset(BuildContext context) {
    final f = widget.travelFraction;
    final horizontalSign = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    return switch (widget.direction) {
      ChromeHidingDirection.toBottom => Offset(0, f),
      ChromeHidingDirection.toTop => Offset(0, -f),
      ChromeHidingDirection.toStart => Offset(-f * horizontalSign, 0),
      ChromeHidingDirection.toEnd => Offset(f * horizontalSign, 0),
      ChromeHidingDirection.none => Offset.zero,
    };
  }

  @override
  Widget build(BuildContext context) {
    final reduced = context.reducedMotion;
    final hiddenOffset = _hiddenOffset(context);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final raw = _controller.value;
          final opacity = _opacity.value.clamp(0.0, 1.0);

          final hidden = raw == 0.0 && !widget.visible;
          Widget content = child!;

          if (!reduced) {
            final t = _spatial.value;

            if (widget.scale) {
              content = Transform.scale(scale: 0.90 + 0.10 * t, child: content);
            }
            if (hiddenOffset != Offset.zero) {
              content = FractionalTranslation(
                translation: Offset(
                  hiddenOffset.dx * (1.0 - t),
                  hiddenOffset.dy * (1.0 - t),
                ),
                child: content,
              );
            }
          }

          return IgnorePointer(
            ignoring: !widget.visible || hidden,
            child: ExcludeSemantics(
              excluding: !widget.visible || hidden,
              child: widget.glass
                  ? GlassOpacity(opacity: opacity, child: content)
                  : Opacity(opacity: opacity, child: content),
            ),
          );
        },
      ),
    );
  }
}
