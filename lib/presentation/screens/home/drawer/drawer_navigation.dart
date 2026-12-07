import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';

/// Pushes [route] from a drawer item and defers closing the drawer until the
/// covering route finishes entering.
void pushFromDrawer(BuildContext context, PageRouteInfo route) {
  scheduleDrawerCloseOnCover(context);
  unawaited(context.router.push(route));
}

/// Schedules [ScaffoldState.closeDrawer] once the route enclosing [context] is
/// completely covered, or closes immediately when there is no covering
/// animation.
@visibleForTesting
void scheduleDrawerCloseOnCover(BuildContext context) {
  final scaffold = Scaffold.maybeOf(context);
  if (scaffold == null || !scaffold.isDrawerOpen) return;

  final secondary = ModalRoute.of(context)?.secondaryAnimation;
  if (secondary == null) {
    scaffold.closeDrawer();
    return;
  }

  // Closing once the pushed opaque route covers home keeps the receding home
  // screen static during the push, removes the drawer's local history entry
  // immediately inside transientCallbacks, and starts the close ticker clock
  // before offstage muting so returning after the transition lands directly on
  // the timeline.
  void onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed &&
        status != AnimationStatus.dismissed) {
      return;
    }
    secondary.removeStatusListener(onStatus);
    if (status == AnimationStatus.completed &&
        scaffold.mounted &&
        scaffold.isDrawerOpen) {
      scaffold.closeDrawer();
    }
  }

  secondary.addStatusListener(onStatus);
}
