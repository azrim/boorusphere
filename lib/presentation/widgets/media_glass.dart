import 'dart:ui';

import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/theme/app_media_chrome.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Blur radius of a glass pane: wide enough that the artwork behind turns into
/// colour and light rather than a second, competing picture.
const double _kGlassBlur = 24;

/// How much a glass pane lifts the colour it blurs, so the pane reads as lit
/// by the artwork behind it instead of greyed out by it.
const double _kGlassSaturation = 1.4;

/// One filter for every pane: saturate, then blur. Built once so the engine
/// can reuse it rather than allocate a filter per frame of a chrome transition.
final ImageFilter _kGlassFilter = ImageFilter.compose(
  outer: ImageFilter.blur(sigmaX: _kGlassBlur, sigmaY: _kGlassBlur),
  inner: ColorFilter.matrix(_saturation(_kGlassSaturation)),
);

List<double> _saturation(double s) {
  const r = 0.2126, g = 0.7152, b = 0.0722;
  final i = 1 - s;
  return [
    r * i + s, g * i, b * i, 0, 0, //
    r * i, g * i + s, b * i, 0, 0, //
    r * i, g * i, b * i + s, 0, 0, //
    0, 0, 0, 1, 0,
  ];
}

/// A pane of frosted glass laid over artwork: the post viewer's bars.
///
/// The pane blurs and saturates what is behind it, takes the
/// [AppMediaChrome.glass] tint, and catches light along its rim. With blur
/// turned off in the settings it falls back to the solid scrim tint, so a
/// label keeps the same contrast either way.
///
/// The glass is a layer of its own beneath [child], so the backdrop filter
/// never carries the controls' own layers. Panes under one [BackdropGroup]
/// share a single read of the screen behind them: one copy of the backdrop
/// per frame instead of one per pane, and no pane reads a copy another pane is
/// still writing, which some GPU drivers render as seams and specks.
class MediaGlass extends ConsumerWidget {
  const MediaGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(DesignTokens.radiusXl),
    ),
  });

  final Widget child;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chrome = AppMediaChrome.of(context);
    final blur = ref.watch(uiSettingStateProvider.select((ui) => ui.blur));

    final pane = CustomPaint(
      foregroundPainter: MediaGlassRim(
        borderRadius: borderRadius,
        rim: chrome.glassRim,
        rimLow: chrome.glassRimLow,
        sheen: chrome.glassSheen,
      ),
      child: ColoredBox(color: blur ? chrome.glass : chrome.scrim),
    );

    return Stack(
      children: [
        Positioned.fill(
          child: ClipRRect(
            clipper: _GlassClipper(borderRadius),
            child: switch ((blur, BackdropGroup.of(context) != null)) {
              (false, _) => pane,
              (true, true) => BackdropFilter.grouped(
                filter: _kGlassFilter,
                child: pane,
              ),
              (true, false) => BackdropFilter(
                filter: _kGlassFilter,
                child: pane,
              ),
            },
          ),
        ),
        child,
      ],
    );
  }
}

/// The light a glass surface catches: a sheen falling from the top edge across
/// the upper half, and a one-pixel rim that is bright along the top and fades
/// toward the bottom. Shared by the viewer's panes and the grid's placards so
/// both read as the same material.
class MediaGlassRim extends CustomPainter {
  const MediaGlassRim({
    required this.borderRadius,
    required this.rim,
    required this.rimLow,
    required this.sheen,
    this.strokeWidth = 1,
  });

  final BorderRadius borderRadius;
  final Color rim;
  final Color rimLow;
  final Color sheen;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = glassRRect(borderRadius, size);

    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.5],
          colors: [sheen, sheen.withValues(alpha: 0)],
        ).createShader(rect),
    );

    final inset = strokeWidth / 2;
    canvas.drawRRect(
      rrect.deflate(inset),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [rim, rimLow],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(MediaGlassRim oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.rim != rim ||
        oldDelegate.rimLow != rimLow ||
        oldDelegate.sheen != sheen ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// The pane's outline at [size], its corners held to half the shorter side:
/// a pill asks for a radius larger than itself, which the renderer does not
/// always scale back down on its own.
RRect glassRRect(BorderRadius borderRadius, Size size) {
  final cap = Radius.circular(size.shortestSide / 2);
  Radius clamp(Radius r) => r.x > cap.x ? cap : r;
  return RRect.fromRectAndCorners(
    Offset.zero & size,
    topLeft: clamp(borderRadius.topLeft),
    topRight: clamp(borderRadius.topRight),
    bottomLeft: clamp(borderRadius.bottomLeft),
    bottomRight: clamp(borderRadius.bottomRight),
  );
}

class _GlassClipper extends CustomClipper<RRect> {
  const _GlassClipper(this.borderRadius);

  final BorderRadius borderRadius;

  @override
  RRect getClip(Size size) => glassRRect(borderRadius, size);

  @override
  bool shouldReclip(_GlassClipper oldClipper) {
    return oldClipper.borderRadius != borderRadius;
  }
}
