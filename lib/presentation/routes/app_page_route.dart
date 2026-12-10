import 'package:boorusphere/presentation/routes/predictive_back_scope.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:flutter/material.dart';

/// How a page moves relative to the one it covers.
enum AppPageMotion {
  /// A page opened from another one: it arrives from the direction of travel
  /// while the page it covers steps back in depth.
  forward,

  /// The page the app opens on. It never arrives over anything, so it only has
  /// the stepping-back leg when covered.
  root,

  /// A page that shares its subject with the one below it so the artwork can
  /// fly between them via Hero without competing page translation.
  shared,
}

/// The app's route transition with fluid spring arrival, depth recede on the
/// covered route, Android predictive back tracking, and reduced-motion support.
class AppPageRoute<T> extends PageRoute<T> {
  AppPageRoute({
    required this.builder,
    super.settings,
    this.motion = AppPageMotion.forward,
    this.opaque = true,
    this.barrierColor = Colors.transparent,
    this.barrierLabel,
    this.maintainState = true,
  });

  final Widget Function(BuildContext context) builder;
  final AppPageMotion motion;

  @override
  final Color? barrierColor;

  @override
  final String? barrierLabel;

  @override
  final bool maintainState;

  @override
  final bool opaque;

  @override
  Duration get transitionDuration => AppMotion.durationPage;

  @override
  Duration get reverseTransitionDuration => AppMotion.durationMedium;

  /// The page below a shared-subject route holds still.
  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) =>
      motion != AppPageMotion.shared;

  late final CurvedAnimation _travel;
  late final CurvedAnimation _fade;
  late final CurvedAnimation _reducedFade;
  late final CurvedAnimation _cover;

  @override
  void install() {
    super.install();
    _travel = CurvedAnimation(
      parent: animation!,
      curve: AppMotion.curveSpringSoft,
      reverseCurve: AppMotion.curveEnter,
    );
    _fade = CurvedAnimation(
      parent: animation!,
      curve: const Interval(0.0, 0.65, curve: AppMotion.curveEnter),
      reverseCurve: const Interval(0.25, 1.0, curve: AppMotion.curveEnter),
    );
    _reducedFade = CurvedAnimation(
      parent: animation!,
      curve: const Interval(0.0, 0.4, curve: AppMotion.curveEnter),
      reverseCurve: const Interval(0.6, 1.0, curve: AppMotion.curveEnter),
    );
    _cover = CurvedAnimation(
      parent: secondaryAnimation!,
      curve: AppMotion.curveShift,
    );
  }

  @override
  void dispose() {
    _travel.dispose();
    _fade.dispose();
    _reducedFade.dispose();
    _cover.dispose();
    super.dispose();
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return PredictiveBackScope(
      route: this,
      builder: (context) => _buildMotion(context, child),
    );
  }

  Widget _buildMotion(BuildContext context, Widget child) {
    final reduced = context.reducedMotion;
    final gesture = popGestureInProgress;

    final Animation<double> fade = reduced
        ? _reducedFade
        : motion == AppPageMotion.forward
        ? kAlwaysCompleteAnimation
        : (gesture ? animation! : _fade);
    final travel = gesture ? animation! : _travel;
    final cover = gesture ? secondaryAnimation! : _cover;

    final page = FadeTransition(opacity: fade, child: child);
    if (reduced) return page;

    final width = MediaQuery.sizeOf(context).width;
    if (width <= 0) return page;
    final direction = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;

    Widget moved = page;
    if (motion == AppPageMotion.forward) {
      moved = SlideTransition(
        position: Tween<Offset>(
          begin: Offset(direction * AppMotion.pageTravel / width, 0),
          end: Offset.zero,
        ).animate(travel),
        child: moved,
      );
    }

    if (motion != AppPageMotion.shared) {
      moved = AnimatedBuilder(
        animation: cover,
        child: moved,
        builder: (context, inner) {
          final t = cover.value.clamp(0.0, 1.0);
          final dx = -direction * AppMotion.pageRecede * t;
          final scale = 1.0 - (1.0 - AppMotion.pageRecedeScale) * t;
          return Transform.translate(
            offset: Offset(dx, 0),
            child: Transform.scale(scale: scale, child: inner),
          );
        },
      );
    }

    return moved;
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }
}
