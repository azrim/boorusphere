import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/theme/app_media_chrome.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Blur of a glass pane in the shader's units: enough that the artwork behind
/// turns into colour and light rather than a second, competing picture.
const double _kGlassBlur = 12;

/// How much a glass pane lifts the colour it blurs, so the pane reads as lit
/// by the artwork behind it instead of greyed out by it.
const double _kGlassSaturation = 1.4;

/// Depth of the rim shading the lightweight shader draws inside the edge.
const double _kGlassThickness = 8;

/// Strength of the specular light along the rim, kept low so the rim reads as
/// an edge catching light rather than a highlight competing with the artwork.
const double _kGlassLight = 0.3;

/// A pane of frosted glass laid over artwork: the post viewer's bars.
///
/// The pane takes the [AppMediaChrome.glass] tint, dark in every theme, since
/// what sits on it is the chrome's light foreground. With blur turned off in
/// the settings it falls back to the solid scrim tint, so a label keeps the
/// same contrast either way.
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
    return GlassPane(
      blur: blur,
      tint: blur ? chrome.glass : chrome.scrim,
      rim: chrome.glassRim,
      rimLow: chrome.glassRimLow,
      sheen: chrome.glassSheen,
      borderRadius: borderRadius,
      child: child,
    );
  }
}

/// How much of the page tone a [SurfaceGlass] keeps: enough that the theme's
/// own text reads at 6:1 or better over white or black artwork, light enough
/// that the colour behind still shows through.
const double _kSurfaceGlassAlpha = 0.76;

/// The [SurfaceGlass.opacity] below which a pane drops its frost and keeps
/// only its thinned tint and rim. Thinned that far, the frost is too faint to
/// read, while its blur would still cost a pass of its own every frame: the
/// blur scales with the pane's presence, so it no longer matches the full
/// panes' blur it could otherwise share, and a blur that small runs at full
/// resolution.
const double _kSurfaceFrostMinOpacity = 0.5;

/// A pane of frosted glass in the page's own tone: the app's chrome that
/// floats over the grid (the search bar, the post menu).
///
/// The tint is [ColorScheme.surface], so the theme's text and icons sit on it
/// as they do on the page. The rim follows [ColorScheme.onSurface]: a light
/// edge on a dark page, a faint dark edge on a light one. With blur turned
/// off the pane is the solid page tone.
class SurfaceGlass extends ConsumerWidget {
  const SurfaceGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(DesignTokens.radiusXl),
    ),
    this.opacity = 1,
  });

  final Widget child;
  final BorderRadius borderRadius;

  /// See [GlassPane.opacity]. Below [_kSurfaceFrostMinOpacity] the pane
  /// keeps its tint and rim but no frost.
  final double opacity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final blur = ref.watch(uiSettingStateProvider.select((ui) => ui.blur));
    return GlassPane(
      blur: blur && opacity >= _kSurfaceFrostMinOpacity,
      tint: blur
          ? scheme.surface.withValues(alpha: _kSurfaceGlassAlpha)
          : scheme.surface,
      rim: scheme.onSurface.withValues(alpha: dark ? 0.24 : 0.14),
      rimLow: scheme.onSurface.withValues(alpha: dark ? 0.06 : 0.08),
      sheen: dark
          ? scheme.onSurface.withValues(alpha: 0.06)
          : scheme.surface.withValues(alpha: 0.5),
      borderRadius: borderRadius,
      opacity: opacity,
      child: child,
    );
  }
}

/// Fades every [GlassPane] below it, the way an [Opacity] fades anything
/// else. Glass cannot fade under an opacity layer (see [GlassPane.opacity]),
/// so a transition that moves glass fades it through this scope instead.
/// Only glass panes read the scope: anything else beneath it does not fade.
class GlassOpacity extends InheritedWidget {
  const GlassOpacity({super.key, required this.opacity, required super.child});

  final double opacity;

  /// The opacity of the nearest scope, or 1 when there is none.
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassOpacity>()?.opacity ?? 1;

  @override
  bool updateShouldNotify(GlassOpacity oldWidget) =>
      oldWidget.opacity != opacity;
}

/// The glass itself: the lightweight liquid-glass shader, which blurs and
/// saturates what is behind it, a [tint] over that, and the shader's own rim
/// shading and specular light. Panes under one [GlassBackdropGroup] share a
/// single read of the screen behind them.
///
/// The glass is a layer of its own beneath [child], so the shader never
/// samples the controls' own layers. With blur turned off the pane is the
/// solid [tint] with a drawn rim and sheen.
class GlassPane extends StatelessWidget {
  const GlassPane({
    super.key,
    required this.child,
    required this.blur,
    required this.tint,
    required this.rim,
    required this.rimLow,
    required this.sheen,
    required this.borderRadius,
    this.opacity = 1,
  });

  final Widget child;
  final bool blur;
  final Color tint;
  final Color rim;
  final Color rimLow;
  final Color sheen;
  final BorderRadius borderRadius;

  /// How present the pane is, from 0 (gone) to 1, multiplied by any
  /// [GlassOpacity] above it. The pane fades through the shader's own
  /// visibility while [child] fades on a layer of its own. Glass must never
  /// sit under an [Opacity]: a backdrop read inside an opacity layer sees that
  /// empty layer instead of the screen, so the pane shows as bare tint until
  /// the fade ends and then frosts all at once.
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final presence = (opacity * GlassOpacity.of(context)).clamp(0.0, 1.0);
    final full = presence == 1;
    final content = full ? child : Opacity(opacity: presence, child: child);

    if (!blur) {
      Color fade(Color color) =>
          full ? color : color.withValues(alpha: color.a * presence);
      return Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              clipper: _GlassClipper(borderRadius),
              child: CustomPaint(
                foregroundPainter: MediaGlassRim(
                  borderRadius: borderRadius,
                  rim: fade(rim),
                  rimLow: fade(rimLow),
                  sheen: fade(sheen),
                ),
                child: ColoredBox(color: fade(tint)),
              ),
            ),
          ),
          content,
        ],
      );
    }

    // The tint is composited as is (clear body), not luminance-matched to the
    // backdrop: the chrome's foreground relies on the tint for its contrast.
    // The shader draws its own rim and specular light, so [rim], [rimLow] and
    // [sheen] only dress the solid fallback above.
    return Stack(
      children: [
        Positioned.fill(
          child: GlassContainer(
            useOwnLayer: true,
            quality: GlassQuality.standard,
            shape: LiquidRoundedSuperellipse(
              borderRadius: borderRadius.topLeft.x,
            ),
            settings: LiquidGlassSettings(
              visibility: presence,
              glassColor: tint,
              bodyMode: GlassBodyMode.clear,
              blur: _kGlassBlur,
              saturation: _kGlassSaturation,
              thickness: _kGlassThickness,
              lightIntensity: _kGlassLight,
            ),
            child: const SizedBox.expand(),
          ),
        ),
        content,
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
