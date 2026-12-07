import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// A [Curve] backed by a physical [SpringSimulation].
///
/// The simulation runs from `0.0` to `1.0` over [settleTime] seconds. Because
/// spatial curves may overshoot `1.0`, use [SpringCurve] only for unbounded
/// transforms (translation, scale, rotation), and keep [AppMotion.curveEnter]
/// or [AppMotion.curveExit] for `[0, 1]`-clamped properties such as opacity and
/// color.
class SpringCurve extends Curve {
  SpringCurve(this.spring, {this.settleTime = 0.45})
    : _sim = SpringSimulation(spring, 0.0, 1.0, 0.0),
      _endCorrection =
          1.0 - SpringSimulation(spring, 0.0, 1.0, 0.0).x(settleTime);

  final SpringDescription spring;
  final double settleTime;
  final SpringSimulation _sim;
  final double _endCorrection;

  @override
  double transformInternal(double t) {
    final raw = _sim.x(t * settleTime);
    return raw + t * _endCorrection;
  }
}

/// Centralized motion language for Boorusphere: physics springs, spatial and
/// tonal curves, durations, and travel distances.
class AppMotion {
  AppMotion._();

  // Durations
  /// Immediate press-down acknowledgment on tactile controls.
  static const Duration durationPress = Duration(milliseconds: 90);

  /// Short opacity handover kept under reduced motion and for instant state
  /// cross-fades.
  static const Duration durationFade = Duration(milliseconds: 120);

  /// Micro-interactions, quick departures, tab indicators, and tile selection.
  static const Duration durationMicro = Duration(milliseconds: 180);

  /// Sheets, dialogs, menus, search panel, and overlay chrome entrances.
  static const Duration durationMedium = Duration(milliseconds: 280);

  /// Route pushes and Hero shared-element flights.
  static const Duration durationPage = Duration(milliseconds: 340);

  /// Deliberate long travel such as scroll-to-top.
  static const Duration durationLong = Duration(milliseconds: 480);

  /// Unified shimmer sweep period for grid skeletons and image placeholders.
  static const Duration durationShimmer = Duration(milliseconds: 1200);

  // Physics springs
  /// Lively, slightly underdamped spring for interactive drag releases,
  /// viewer dismiss snap-back, search panel flings, and tactile feedback.
  static final SpringDescription springTactile =
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 420.0,
        ratio: 0.78,
      );

  /// Smooth, gently damped spring for sheet panel switches and medium settles.
  static final SpringDescription springFluid =
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 320.0,
        ratio: 0.88,
      );

  /// Fast, crisp spring for `PageView` page snaps and unzoom settles.
  static final SpringDescription springSnappy =
      SpringDescription.withDampingRatio(
        mass: 0.6,
        stiffness: 700.0,
        ratio: 0.92,
      );

  /// Critically damped spring with zero overshoot for edge-sensitive surfaces.
  static final SpringDescription springCriticallyDamped =
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 380.0,
        ratio: 1.0,
      );

  // Curves
  /// Gentle spatial spring curve (~2% overshoot) for entrances, menus,
  /// dialogs, and zoom-in gestures.
  static final Curve curveSpringSoft = SpringCurve(
    SpringDescription.withDampingRatio(
      mass: 1.0,
      stiffness: 360.0,
      ratio: 0.82,
    ),
    settleTime: 0.45,
  );

  /// Tactile spatial spring curve (~6% overshoot) for micro-interactions such
  /// as tile selection, favorite toggle pop, and PIN dot fill.
  static final Curve curveSpringPop = SpringCurve(
    SpringDescription.withDampingRatio(
      mass: 1.0,
      stiffness: 480.0,
      ratio: 0.68,
    ),
    settleTime: 0.45,
  );

  /// Fluid deceleration curve strictly bounded to `[0, 1]` for opacity, color,
  /// size, and non-overshoot transitions.
  static const Curve curveEnter = Cubic(0.16, 1.0, 0.3, 1.0);

  /// Brisk deceleration curve strictly bounded to `[0, 1]` for departures.
  static const Curve curveExit = Cubic(0.23, 1.0, 0.32, 1.0);

  /// Asymmetric shift curve for covered surfaces receding or returning.
  static const Curve curveShift = Cubic(0.45, 0.0, 0.2, 1.0);

  // Distances & scales
  /// Horizontal travel in dp for an arriving route.
  static const double pageTravel = 36.0;

  /// Horizontal parallax recede in dp for a covered route.
  static const double pageRecede = 18.0;

  /// Subtle depth scale applied to a covered opaque route.
  static const double pageRecedeScale = 0.975;

  /// Short vertical/axial travel in dp for contextual overlay chrome.
  static const double chromeTravel = 10.0;

  /// Starting scale for modal dialog entrances.
  static const double dialogScale = 0.92;

  /// Resting scale for a selected timeline tile inside its slot.
  static const double pickScale = 0.92;

  /// Tactile press-down scale for interactive cards and keypad buttons.
  static const double pressScale = 0.95;

  /// Minimum scale reached at full interactive viewer pull-to-dismiss drag.
  static const double dismissMinScale = 0.86;

  /// Minimum viewer stage backdrop opacity during pull-to-dismiss.
  static const double dismissMinBackdrop = 0.22;
}
