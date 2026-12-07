import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:flutter/material.dart';

/// Displays a modal dialog with the app's unified spring-scale and fade
/// transition.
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
      Theme.of(context).dialogTheme.barrierColor ?? Colors.black54;

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: barrierColor,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    transitionDuration: reduced
        ? AppMotion.durationFade
        : AppMotion.durationMedium,
    pageBuilder: (context, animation, secondaryAnimation) => builder(context),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final isForward =
          animation.status == AnimationStatus.forward ||
          animation.status == AnimationStatus.completed;
      final opacityCurve = isForward
          ? AppMotion.curveEnter
          : AppMotion.curveExit;
      final opacity = opacityCurve.transform(animation.value).clamp(0.0, 1.0);

      if (context.reducedMotion) {
        return FadeTransition(
          opacity: AlwaysStoppedAnimation(opacity),
          child: child,
        );
      }

      final spatialCurve = isForward
          ? AppMotion.curveSpringSoft
          : AppMotion.curveExit;
      final t = spatialCurve.transform(animation.value);
      final scale = AppMotion.dialogScale + (1.0 - AppMotion.dialogScale) * t;
      final offsetY = AppMotion.chromeTravel * (1.0 - t);

      return Opacity(
        opacity: opacity,
        child: Transform.translate(
          offset: Offset(0, offsetY),
          child: Transform.scale(scale: scale, child: child),
        ),
      );
    },
  );
}
