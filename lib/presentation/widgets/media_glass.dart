import 'dart:ui' as ui;

import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/theme/app_media_chrome.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

/// The lens shader's optics, in logical pixels: the band along the edge where
/// the artwork bends, the deepest the bend reaches at the rim, and the width
/// of the lit rim. The band never runs deeper than the pane's corner.
const double _kLensBand = 12;
const double _kLensBend = 18;
const double _kLensRimWidth = 1.5;

/// The lens's lit rim: an edge catching light, faint enough that a label
/// beside it keeps its contrast.
const double _kLensRimLight = 0.32;

/// The clear material barely lifts the colour it shows: the artwork through
/// the pane keeps its own colour.
const double _kLensSaturation = 1.1;

/// How far the lens pulls a bright backdrop down, the dimming the clear
/// material takes over bright content: dark artwork passes untouched and a
/// white page loses this much of itself.
const double _kLensBodyShade = 0.28;

/// A pane of glass laid over artwork: the post viewer's bars.
///
/// The bars are the clear glass set over photos and video: no frost and no
/// blur, the artwork bending along the rim, a lit edge, and bright artwork
/// pulled down under the tint. Each pane is one backdrop filter running the
/// lens shader over its own pixels, and the panes under one
/// [GlassBackdropGroup] share one read of the screen. On a renderer that
/// cannot run a shader as a filter the pane draws the lightweight frosted
/// glass instead.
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
      lens: true,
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

/// The glass itself: the clear lens when [lens] is set, otherwise the
/// lightweight liquid-glass shader, which blurs and saturates what is behind
/// it, a [tint] over that, and the shader's own rim shading and specular
/// light. Panes under one [GlassBackdropGroup] share a single read of the
/// screen behind them.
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
    this.lens = false,
  });

  final Widget child;
  final bool blur;

  /// Whether the pane draws the clear lens, which bends the backdrop along
  /// the rim, instead of the lightweight frosted glass.
  final bool lens;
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

    if (lens && ui.ImageFilter.isShaderFilterSupported) {
      return Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              clipper: _GlassClipper(borderRadius),
              child: _Lens(
                tint: tint,
                radius: borderRadius.topLeft.x,
                presence: presence,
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

/// The lens program, loaded once for every pane.
Future<ui.FragmentProgram>? _lensProgram;

/// The viewer's lens glass: one backdrop filter running the lens shader over
/// the pane, sharing its group's read of the backdrop. Until the shader has
/// loaded the pane shows its bare tint.
class _Lens extends StatefulWidget {
  const _Lens({
    required this.tint,
    required this.radius,
    required this.presence,
  });

  final Color tint;
  final double radius;
  final double presence;

  @override
  State<_Lens> createState() => _LensState();
}

class _LensState extends State<_Lens> {
  ui.FragmentProgram? _program;

  @override
  void initState() {
    super.initState();
    final load = _lensProgram ??= ui.FragmentProgram.fromAsset(
      'shaders/media_lens.frag',
    );
    load.then((program) {
      if (mounted) setState(() => _program = program);
    }, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final program = _program;
    if (program == null) {
      return ColoredBox(
        color: widget.tint.withValues(alpha: widget.tint.a * widget.presence),
      );
    }
    return _LensFilter(
      program: program,
      tint: widget.tint,
      radius: widget.radius,
      presence: widget.presence,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      backdropKey: GlassBackdropGroup.keyOf(context),
    );
  }
}

class _LensFilter extends LeafRenderObjectWidget {
  const _LensFilter({
    required this.program,
    required this.tint,
    required this.radius,
    required this.presence,
    required this.devicePixelRatio,
    required this.backdropKey,
  });

  final ui.FragmentProgram program;
  final Color tint;
  final double radius;
  final double presence;
  final double devicePixelRatio;
  final BackdropKey? backdropKey;

  @override
  _RenderLensFilter createRenderObject(BuildContext context) =>
      _RenderLensFilter(program.fragmentShader())
        ..tint = tint
        ..radius = radius
        ..presence = presence
        ..devicePixelRatio = devicePixelRatio
        ..backdropKey = backdropKey;

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderLensFilter renderObject,
  ) {
    renderObject
      ..tint = tint
      ..radius = radius
      ..presence = presence
      ..devicePixelRatio = devicePixelRatio
      ..backdropKey = backdropKey;
  }
}

class _RenderLensFilter extends RenderBox {
  _RenderLensFilter(this._shader);

  final ui.FragmentShader _shader;
  final LayerHandle<BackdropFilterLayer> _layer =
      LayerHandle<BackdropFilterLayer>();

  Color _tint = const Color(0x00000000);
  set tint(Color value) {
    if (value == _tint) return;
    _tint = value;
    markNeedsPaint();
  }

  double _radius = 0;
  set radius(double value) {
    if (value == _radius) return;
    _radius = value;
    markNeedsPaint();
  }

  double _presence = 1;
  set presence(double value) {
    if (value == _presence) return;
    _presence = value;
    markNeedsPaint();
  }

  double _devicePixelRatio = 1;
  set devicePixelRatio(double value) {
    if (value == _devicePixelRatio) return;
    _devicePixelRatio = value;
    markNeedsPaint();
  }

  BackdropKey? _backdropKey;
  set backdropKey(BackdropKey? value) {
    if (value == _backdropKey) return;
    _backdropKey = value;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_presence <= 0) {
      _layer.layer = null;
      return;
    }
    // The shader works in the backdrop's pixels, which start at the screen's
    // origin: the pane's place there is read on every paint, so a pane that
    // slides in keeps its bend on its own edge.
    final dpr = _devicePixelRatio;
    final origin = localToGlobal(Offset.zero) * dpr;
    final width = size.width * dpr;
    final height = size.height * dpr;
    final radius = _radius * dpr;
    final shortSide = size.shortestSide * dpr;
    final cornerRadius = radius < shortSide / 2 ? radius : shortSide / 2;
    final band = _kLensBand * dpr;

    var i = 0;
    void put(double value) => _shader.setFloat(i++, value);
    put(0);
    put(0);
    put(origin.dx);
    put(origin.dy);
    put(width);
    put(height);
    put(cornerRadius);
    put(band < cornerRadius ? band : cornerRadius);
    put(_kLensBend * dpr);
    put(_tint.r);
    put(_tint.g);
    put(_tint.b);
    put(_tint.a);
    put(_kLensSaturation);
    put(_kLensBodyShade);
    put(_kLensRimLight);
    put(_kLensRimWidth * dpr);
    put(_presence.clamp(0.0, 1.0));

    final layer = _layer.layer ??= BackdropFilterLayer();
    layer
      ..filter = ui.ImageFilter.shader(_shader)
      ..backdropKey = _backdropKey;
    context.pushLayer(layer, (context, offset) {}, offset);
  }

  @override
  void dispose() {
    _layer.layer = null;
    _shader.dispose();
    super.dispose();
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
