import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/media_glass.dart';
import 'package:flutter/material.dart';

/// How much the screen dims behind a dialog: enough to mark it modal, light
/// enough that the dialog's glass still has the page to show through.
const double _kBarrierOpacity = 0.32;

/// Displays a modal dialog with the app's unified spring-scale and fade
/// transition.
///
/// The dialog fades through a [GlassOpacity] scope rather than an opacity
/// layer, which would blank the glass behind it, so [builder] returns a dialog
/// on glass: a `GlassDialog` or `GlassAlertDialog`.
///
/// Under reduced motion, scale and vertical lift collapse and only a short fade
/// remains.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
}) {
  final reduced = context.reducedMotion;
  final barrierColor =
      Theme.of(context).dialogTheme.barrierColor ??
      Theme.of(context).colorScheme.scrim.withValues(alpha: _kBarrierOpacity);
  final themes = InheritedTheme.capture(
    from: context,
    to: Navigator.of(context, rootNavigator: useRootNavigator).context,
  );

  return Navigator.of(context, rootNavigator: useRootNavigator).push<T>(
    _AppDialogRoute<T>(
      builder: builder,
      themes: themes,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      reducedMotion: reduced,
      settings: routeSettings,
    ),
  );
}

class _AppDialogRoute<T> extends PopupRoute<T> {
  _AppDialogRoute({
    required this.builder,
    required this.themes,
    required this.barrierDismissible,
    required this.barrierColor,
    required this.barrierLabel,
    required this.reducedMotion,
    super.settings,
  });

  final WidgetBuilder builder;
  final CapturedThemes themes;
  final bool reducedMotion;

  @override
  final bool barrierDismissible;

  @override
  final Color? barrierColor;

  @override
  final String? barrierLabel;

  @override
  Duration get transitionDuration =>
      reducedMotion ? AppMotion.durationFade : AppMotion.durationMedium;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? AppMotion.durationFade : AppMotion.durationMicro;

  late final CurvedAnimation _opacity;
  late final CurvedAnimation _spatial;

  @override
  void install() {
    super.install();
    _opacity = CurvedAnimation(
      parent: animation!,
      curve: AppMotion.curveEnter,
      reverseCurve: AppMotion.curveExit,
    );
    _spatial = CurvedAnimation(
      parent: animation!,
      curve: AppMotion.curveSpringSoft,
      reverseCurve: AppMotion.curveExit,
    );
  }

  @override
  void dispose() {
    _opacity.dispose();
    _spatial.dispose();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return themes.wrap(Builder(builder: builder));
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final opacity = _opacity.value.clamp(0.0, 1.0);
    if (context.reducedMotion) {
      return GlassOpacity(opacity: opacity, child: child);
    }

    final t = _spatial.value;
    final scale = AppMotion.dialogScale + (1.0 - AppMotion.dialogScale) * t;
    final offsetY = AppMotion.chromeTravel * (1.0 - t);

    return GlassOpacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(0, offsetY),
        child: Transform.scale(scale: scale, child: child),
      ),
    );
  }
}
