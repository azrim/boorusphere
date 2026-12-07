import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:flutter/material.dart';

extension BuildContextExt on BuildContext {
  ThemeData get theme => Theme.of(this);
  NavigatorState get navigator => Navigator.of(this);

  /// Subscribes to all aspects of MediaQuery. Prefer the aspect-scoped
  /// accessors below ([mqSize], [mqPadding], [mqViewPadding], [mqViewInsets],
  /// [mqDpr]) when only one aspect is needed; they avoid invalidation on
  /// unrelated MediaQuery changes (keyboard, rotation, etc.).
  MediaQueryData get mediaQuery => MediaQuery.of(this);

  Size get mqSize => MediaQuery.sizeOf(this);
  EdgeInsets get mqPadding => MediaQuery.paddingOf(this);
  EdgeInsets get mqViewPadding => MediaQuery.viewPaddingOf(this);
  EdgeInsets get mqViewInsets => MediaQuery.viewInsetsOf(this);
  double get mqDpr => MediaQuery.devicePixelRatioOf(this);

  ScaffoldMessengerState get scaffoldMessenger => ScaffoldMessenger.of(this);
  IconThemeData get iconTheme => IconTheme.of(this);

  Brightness get brightness => theme.brightness;
  ColorScheme get colorScheme => theme.colorScheme;
  bool get isDarkThemed => brightness == Brightness.dark;
  bool get isLightThemed => brightness == Brightness.light;

  /// Whether the platform asks for reduced motion ("Remove animations" on
  /// Android, Reduce Motion on iOS). Spatial movement and scale collapse to an
  /// instant change while short opacity fades remain to signal state changes.
  bool get reducedMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;

  /// [duration], or [Duration.zero] when [reducedMotion] is enabled.
  Duration motionDuration(Duration duration) =>
      reducedMotion ? Duration.zero : duration;

  /// [duration] for normal motion, or [AppMotion.durationFade] under
  /// [reducedMotion] so opacity-only transitions stay perceptible.
  Duration motionFadeDuration([Duration duration = AppMotion.durationFade]) =>
      reducedMotion ? AppMotion.durationFade : duration;

  /// [curve] for normal motion, or [AppMotion.curveEnter] under
  /// [reducedMotion] so spring overshoot is suppressed.
  Curve motionCurve(Curve curve) =>
      reducedMotion ? AppMotion.curveEnter : curve;
}
