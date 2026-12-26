import 'dart:async';
import 'dart:math';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/app_lock/app_lock_state.dart';
import 'package:boorusphere/presentation/provider/fullscreen_state.dart';
import 'package:boorusphere/presentation/provider/settings/content_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/gesture_setting_state.dart';
import 'package:boorusphere/presentation/routes/app_page_route.dart';
import 'package:boorusphere/presentation/routes/route_visibility.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/screens/post/hooks/precache_posts.dart';
import 'package:boorusphere/presentation/screens/post/hooks/surface_landed.dart';
import 'package:boorusphere/presentation/screens/post/post_details_sheet.dart';
import 'package:boorusphere/presentation/screens/post/post_media.dart';
import 'package:boorusphere/presentation/screens/post/post_toolbox.dart';
import 'package:boorusphere/presentation/screens/post/post_viewer_controller.dart';
import 'package:boorusphere/presentation/theme/app_haptics.dart';
import 'package:boorusphere/presentation/theme/app_media_chrome.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/app_typography.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/utils/gestures/single_pointer_horizontal_drag_recognizer.dart';
import 'package:boorusphere/presentation/utils/gestures/single_pointer_vertical_drag_recognizer.dart';
import 'package:boorusphere/presentation/utils/gestures/swipe_mode.dart';
import 'package:boorusphere/presentation/utils/slideshow.dart';
import 'package:boorusphere/presentation/widgets/media_glass.dart';
import 'package:boorusphere/presentation/widgets/motion/chrome_visibility.dart';
import 'package:boorusphere/presentation/widgets/styled_overlay_region.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:boorusphere/utils/volume_keys.dart';
import 'package:boorusphere/utils/wakelock.dart';
import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassBackdropGroup;

/// Where the opening moment hands over from the artwork to the chrome: the
/// point in the route's own transition at which the surface is solid, so the
/// controls arrive over something rather than over a fade.
const double _chromeHandover = 0.55;

class EnhancedPostViewer extends HookConsumerWidget {
  const EnhancedPostViewer({
    super.key,
    required this.initial,
    required this.posts,
    this.swipeMode = SwipeMode.horizontal,
    this.swipeThreshold = 100.0,
    this.enableSwipeToDetails = true,
    this.enableSwipeToDismiss = true,
  });

  final int initial;
  final Iterable<Post> posts;
  final SwipeMode swipeMode;
  final double swipeThreshold;
  final bool enableSwipeToDetails;
  final bool enableSwipeToDismiss;

  static void open(
    BuildContext context, {
    required int index,
    required Iterable<Post> posts,
    SwipeMode swipeMode = SwipeMode.horizontal,
    double swipeThreshold = 100.0,
    bool enableSwipeToDetails = true,
    bool enableSwipeToDismiss = true,
  }) {
    // Capture the container before pushing the route
    final container = ProviderScope.containerOf(context);
    context.navigator.push(
      AppPageRoute(
        opaque: false,
        motion: AppPageMotion.shared,
        builder: (context) {
          return UncontrolledProviderScope(
            container: container,
            child: EnhancedPostViewer(
              initial: index,
              posts: posts,
              swipeMode: swipeMode,
              swipeThreshold: swipeThreshold,
              enableSwipeToDetails: enableSwipeToDetails,
              enableSwipeToDismiss: enableSwipeToDismiss,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timelineController = ref.watch(timelineControllerProvider);
    final session = ref.watch(searchSessionProvider);
    // Keep the list identity stable across rebuilds: the slideshow and the
    // page listener compare posts by index, and re-copying the iterable on
    // every provider tick would also re-register their status listeners.
    final postsList = useMemoized(posts.toList, [posts]);

    final controller = useMemoized(
      () => PostViewerController(
        initialPage: initial,
        totalPages: postsList.length,
        swipeMode: swipeMode,
        viewMode: swipeMode == SwipeMode.vertical
            ? ViewMode.vertical
            : ViewMode.horizontal,
      ),
      [initial, postsList.length, swipeMode],
    );

    // Whether this viewer is the route on screen. Another timeline can be
    // pushed above it (related posts, tag search) while it stays mounted, so
    // the process-wide hooks below have to know when to let go.
    final routeVisible = useRouteVisible(
      ModalRoute.of(context),
      appRouteObserver,
    );

    // The artwork leads. Chrome waits until the viewer surface has landed, so
    // the flight is the only thing moving when a post opens and the controls
    // arrive once there is something to control. On the way out the same gate
    // hands back: the chrome leaves while the artwork is still returning.
    // Reduced motion removes the flight, so there is nothing left to wait for.
    final surfaceLanded = useSurfaceLanded(
      ModalRoute.of(context)?.animation,
      handover: _chromeHandover,
      enabled: !context.reducedMotion,
    );

    // The lock cover is a shell sibling, not a route: the observer above
    // never hears about it. While it is up, nothing here may answer hardware
    // keys, hold the display awake, or keep the slideshow advancing.
    final locked = ref.watch(appLockProvider.select((it) => it.isLocked));

    final slideshowInterval = ref.watch(
      contentSettingStateProvider.select((it) => it.slideshowInterval),
    );
    final slideshowDirection = ref.watch(
      contentSettingStateProvider.select((it) => it.slideshowDirection),
    );
    final volumeKeyNavigation = ref.watch(
      contentSettingStateProvider.select((it) => it.volumeKeyNavigation),
    );

    final slideshowPlaying = useState(false);
    final slideshowAdvanceInFlight = useRef(false);
    final slideshowTarget = useRef<int?>(null);
    final random = useMemoized(Random.new);
    final slideshowAnimator = useAnimationController(
      duration: Duration(seconds: slideshowInterval),
    );

    bool isVideoPage(int index) =>
        index >= 0 &&
        index < postsList.length &&
        postsList[index].content.isVideo;

    void stopSlideshow() {
      slideshowTarget.value = null;
      if (!slideshowPlaying.value) return;
      slideshowAnimator.stop();
      slideshowPlaying.value = false;
    }

    void startSlideshow() {
      if (postsList.isEmpty || isVideoPage(controller.page)) return;
      slideshowPlaying.value = true;
      slideshowAnimator.forward(from: 0);
    }

    void toggleSlideshow() {
      if (slideshowPlaying.value) {
        stopSlideshow();
      } else {
        startSlideshow();
      }
    }

    Future<void> advanceSlideshow() async {
      if (!slideshowPlaying.value || ref.read(appLockProvider).isLocked) return;

      final next = nextSlideshowPage(
        current: controller.page,
        total: postsList.length,
        direction: slideshowDirection,
        random: random,
      );
      if (next == null) {
        stopSlideshow();
        return;
      }

      slideshowTarget.value = next;
      slideshowAdvanceInFlight.value = true;
      try {
        await controller.animateToPage(
          next,
          duration: context.motionDuration(AppMotion.durationMedium),
        );
      } finally {
        slideshowAdvanceInFlight.value = false;
      }

      // The viewer can close while the step is in flight: disposal completes
      // the animation's future, and this continuation lands after the hook
      // that owns the timer is gone. Nothing below may touch it then.
      if (!context.mounted) return;
      if (!slideshowPlaying.value) return;
      if (isVideoPage(next)) {
        slideshowTarget.value = null;
        stopSlideshow();
        return;
      }
      slideshowAnimator.forward(from: 0);
    }

    // Sheet controller for details
    final sheetController = useMemoized(DraggableScrollableController.new);

    /// Moves the sheet to [size]. A reduced-motion setting collapses every
    /// duration to zero, which the controller refuses, so that case jumps: the
    /// same destination without the travel.
    Future<void> moveSheet(double size, Duration duration) async {
      if (!sheetController.isAttached) return;
      if (duration == Duration.zero) {
        sheetController.jumpTo(size);
        return;
      }

      await sheetController.animateTo(
        size,
        duration: duration,
        curve: AppMotion.curveEnter,
      );
    }

    // Interactive pull-to-dismiss vertical offset in logical pixels.
    final dismissController = useAnimationController(
      lowerBound: double.negativeInfinity,
      upperBound: double.infinity,
      initialValue: 0.0,
    );
    final isDraggingDismiss = useMemoized(() => ValueNotifier<bool>(false));
    useEffect(() => isDraggingDismiss.dispose, [isDraggingDismiss]);

    // The share the details sheet opens at for the panel it is showing. The
    // sheet measures its own content and publishes the value here, so opening
    // it never borrows another panel's height.
    final sheetOpenSize = useMemoized(
      () => ValueNotifier<double>(PostDetailsSheet.initialOpenSize),
    );
    final sheetExpanded = useState(false);
    // Whether the visible image is zoomed in. Back has to undo that before
    // it leaves the viewer, so the state lives here as well as in PostMedia.
    final zoomed = useState(false);
    final zoomResetTick = useMemoized(() => ValueNotifier<int>(0));

    // Post notifier for details sheet. Empty deps because the notifier
    // must survive parent rebuilds; `onPageChanged` updates its .value
    // directly. [postsList] was a wrong dep: posts.toList() creates a
    // new List each build, causing useMemoized to recreate the notifier
    // (resetting to the initial post) whenever a watched provider fires.
    final currentPostNotifier = useMemoized(
      () => ValueNotifier<Post>(
        postsList.isNotEmpty ? postsList[initial] : Post.empty,
      ),
    );

    useEffect(() {
      void listener() {
        final size = sheetController.size;
        sheetExpanded.value = size > 0.1;

        // Hide overlay when sheet is expanded
        if (size > 0.1) {
          controller.forceHideUI();
          // Reading the post details is a deliberate stop, not a pause the
          // slideshow should resume from on its own once the sheet closes.
          stopSlideshow();
        } else {
          controller.restoreUI();
        }
      }

      sheetController.addListener(listener);
      return () => sheetController.removeListener(listener);
    }, [sheetController, slideshowAnimator]);

    final fullscreen = ref.watch(fullscreenStateProvider);
    final showAppbar = useState(true);
    final loadOriginal = ref.watch(
      contentSettingStateProvider.select((it) => it.loadOriginal),
    );
    final precachePosts = usePrecachePosts(ref, postsList);
    useEffect(() {
      precachePosts(controller.page, loadOriginal);
      return null;
    }, [loadOriginal]);

    final activeSwipeMode = useState(swipeMode);
    final isVerticalMode = activeSwipeMode.value == SwipeMode.vertical;
    final isLargeScreen = MediaQuery.sizeOf(context).width > 600;

    void toggleSwipeMode() {
      final next = activeSwipeMode.value == SwipeMode.vertical
          ? SwipeMode.horizontal
          : SwipeMode.vertical;
      activeSwipeMode.value = next;
      unawaited(
        ref.read(gestureSettingStateProvider.notifier).updateSwipeMode(next),
      );
    }

    useEffect(() => zoomResetTick.dispose, [zoomResetTick]);

    useEffect(() {
      showAppbar.value = !fullscreen;
    }, [fullscreen]);

    useEffect(() {
      controller.pageController.addListener(() {
        final page = controller.pageController.page;

        final pageNum = page?.round();
        if (pageNum != null && pageNum != controller.page) {
          controller.updateCurrentPage(pageNum);
          timelineController.scrollTo(pageNum);

          // Reset sheet when page changes
          if (sheetController.isAttached && sheetController.size > 0) {
            unawaited(
              moveSheet(0, context.motionDuration(AppMotion.durationMicro)),
            );
          }
        }
      });

      Future(() => timelineController.scrollTo(initial));
      return () {
        controller.dispose();
        currentPostNotifier.dispose();
        sheetOpenSize.dispose();
      };
    }, []);

    useEffect(() {
      void onStatus(AnimationStatus status) {
        if (status == AnimationStatus.completed) {
          unawaited(advanceSlideshow());
        }
      }

      slideshowAnimator.addStatusListener(onStatus);
      return () => slideshowAnimator.removeStatusListener(onStatus);
    }, [slideshowAnimator, postsList, slideshowDirection]);

    // A new interval takes effect from the current post instead of waiting for
    // the old, possibly minutes-long, cycle to finish.
    useEffect(() {
      slideshowAnimator.duration = Duration(seconds: slideshowInterval);
      if (slideshowPlaying.value) {
        slideshowAnimator.forward(from: 0);
      }
      return null;
    }, [slideshowInterval]);

    // The cover does not mute tickers, so a running show would keep advancing
    // behind the gate. Stop for good, like the details sheet does: playing
    // again is a deliberate tap, not something that happens on unlock.
    useEffect(() {
      if (locked) stopSlideshow();
      return null;
    }, [locked]);

    // A non-opaque route over the viewer (the download dialog, a choice
    // sheet) does not mute its tickers either: a running show would keep
    // stepping pages under the very dialog that was opened from one of them.
    // Stop for good, like the lock cover does; resuming is a deliberate tap.
    useEffect(() {
      if (!routeVisible) stopSlideshow();
      return null;
    }, [routeVisible]);

    useEffect(() {
      final listener = AppLifecycleListener(
        onPause: stopSlideshow,
        onHide: stopSlideshow,
      );
      return listener.dispose;
    }, [slideshowAnimator]);

    final volumeKeysActive =
        volumeKeyNavigation && !sheetExpanded.value && routeVisible && !locked;
    // Capture follows the viewer, not the process. A covered page must not
    // keep answering: a related post can push a timeline above it, where the
    // buttons belong to media volume again. Stacked viewers hand the keys back
    // to the one underneath when they close, which a plain enable/disable
    // switch would lose. The handler reads the sheet and zoom state when a
    // press arrives, so it always reflects what is on screen then.
    useEffect(() {
      if (!volumeKeysActive) {
        unawaited(VolumeKeys.release(controller));
        return null;
      }

      unawaited(
        VolumeKeys.acquire(controller, (direction) {
          // A zoomed image owns the volume keys' neighbour gestures; stepping
          // the page while the user is panning would lose their place.
          if (sheetExpanded.value ||
              zoomed.value ||
              ref.read(appLockProvider).isLocked) {
            return;
          }
          if (direction == VolumeKeyDirection.up) {
            unawaited(
              controller.nextPage(
                duration: context.motionDuration(AppMotion.durationMedium),
              ),
            );
          } else {
            unawaited(
              controller.previousPage(
                duration: context.motionDuration(AppMotion.durationMedium),
              ),
            );
          }
        }),
      );
      return null;
    }, [volumeKeysActive, controller]);
    useEffect(() {
      return () => unawaited(VolumeKeys.release(controller));
    }, [controller]);

    // The screen-on request belongs to the visible viewer as well: a covered
    // page must not keep the display awake above it, and a stacked viewer must
    // not turn the request off for this one when it closes. The lock cover
    // counts as covered. The manager counts holders, so the covered page
    // letting go first cannot cancel the viewer that was just pushed on top.
    useEffect(() {
      if (routeVisible && !locked) {
        wakelockManager.acquire(controller);
      } else {
        wakelockManager.release(controller);
      }
      return null;
    }, [routeVisible, locked, controller]);
    useEffect(() {
      return () => wakelockManager.release(controller);
    }, [controller]);

    // Immersive mode belongs to the screen this viewer owns. Covering it with
    // a related timeline used to keep the system bars hidden on that page, and
    // a viewer pushed from it opened already fullscreen because the flag
    // outlives the viewer that set it. Let go as soon as this route is no
    // longer on top; entering fullscreen again is a deliberate action.
    useEffect(() {
      if (!routeVisible || locked) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          ref.read(fullscreenStateProvider.notifier).reset();
        });
      }
      return null;
    }, [routeVisible, locked]);

    void expandSheet() {
      unawaited(
        moveSheet(
          sheetOpenSize.value,
          context.motionDuration(AppMotion.durationMedium),
        ),
      );
    }

    void snapBackDismiss(double velocity) {
      if (context.reducedMotion) {
        dismissController.animateTo(
          0.0,
          duration: AppMotion.durationFade,
          curve: AppMotion.curveEnter,
        );
        return;
      }
      dismissController.animateWith(
        SpringSimulation(
          AppMotion.springTactile,
          dismissController.value,
          0.0,
          velocity,
        ),
      );
    }

    final verticalGesturesActive =
        !isVerticalMode && (enableSwipeToDetails || enableSwipeToDismiss);

    void onVerticalDragStart() {
      if (!verticalGesturesActive || sheetExpanded.value || zoomed.value) {
        return;
      }
      dismissController.stop();
      isDraggingDismiss.value = true;
    }

    void onVerticalDragUpdate(double deltaY) {
      if (!isDraggingDismiss.value) return;
      final next = dismissController.value + deltaY;
      if (next < 0) {
        if (!enableSwipeToDetails) {
          dismissController.value = 0.0;
        } else {
          // Asymptotic rubber-band resistance upward before opening details.
          final headroom = (1.0 - (-dismissController.value / 80.0)).clamp(
            0.05,
            1.0,
          );
          dismissController.value =
              (dismissController.value + deltaY * 0.45 * headroom).clamp(
                -80.0,
                0.0,
              );
        }
      } else {
        dismissController.value = enableSwipeToDismiss ? next : 0.0;
      }
    }

    void onVerticalDragEnd(double velocityY) {
      if (!isDraggingDismiss.value) return;
      isDraggingDismiss.value = false;
      final dy = dismissController.value;

      if (enableSwipeToDetails &&
          (dy < -45 || (velocityY < -250 && dy <= 10))) {
        fireHaptic(ref, AppHaptics.of(context).select);
        snapBackDismiss(velocityY);
        expandSheet();
        return;
      }

      if (enableSwipeToDismiss &&
          (dy >= swipeThreshold || (velocityY > 450 && dy > 20))) {
        fireHaptic(ref, AppHaptics.of(context).commit);
        Navigator.of(context).maybePop().then((didPop) {
          if (!didPop && context.mounted) {
            snapBackDismiss(velocityY);
          }
        });
        return;
      }

      snapBackDismiss(velocityY);
    }

    void onVerticalDragCancel() {
      if (!isDraggingDismiss.value) return;
      isDraggingDismiss.value = false;
      snapBackDismiss(0.0);
    }

    VoidCallback? onSwipeUp;
    VoidCallback? onSwipeDown;
    if (!isVerticalMode) {
      if (enableSwipeToDetails) {
        onSwipeUp = expandSheet;
      }
      if (enableSwipeToDismiss) {
        onSwipeDown = () {
          Navigator.of(context).maybePop();
        };
      }
    }

    final stageColor = AppMediaChrome.of(context).stage;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final dismissRange = screenHeight > 0 ? screenHeight * 0.45 : 360.0;
    final chromeVisibleListenable = useMemoized(
      () => Listenable.merge([
        controller.overlayShownListenable,
        isDraggingDismiss,
      ]),
      [controller.overlayShownListenable, isDraggingDismiss],
    );
    final chromeVisibleNotifier = useMemoized(() => ValueNotifier<bool>(true));
    useEffect(() => chromeVisibleNotifier.dispose, [chromeVisibleNotifier]);

    void syncChromeVisible() {
      chromeVisibleNotifier.value =
          surfaceLanded &&
          !isDraggingDismiss.value &&
          controller.overlayShownListenable.value &&
          !fullscreen;
    }

    useEffect(() {
      syncChromeVisible();
      chromeVisibleListenable.addListener(syncChromeVisible);
      return () => chromeVisibleListenable.removeListener(syncChromeVisible);
    }, [surfaceLanded, fullscreen, chromeVisibleListenable]);

    void handlePostTap() {
      if (sheetExpanded.value) {
        unawaited(
          moveSheet(0, context.motionDuration(AppMotion.durationMicro)),
        );
        return;
      }
      final wantVisible = !chromeVisibleNotifier.value;
      if (wantVisible) {
        controller.showOverlay();
        if (fullscreen) {
          unawaited(ref.read(fullscreenStateProvider.notifier).toggle());
        }
      } else {
        controller.hideOverlay();
        if (!fullscreen) {
          unawaited(ref.read(fullscreenStateProvider.notifier).toggle());
        }
      }
    }

    final navListenable = useMemoized(
      () => Listenable.merge([
        controller.pageListenable,
        chromeVisibleListenable,
      ]),
      [controller.pageListenable, chromeVisibleListenable],
    );

    return PopScope(
      // Back closes the sheet, then resets a zoom, then leaves the viewer.
      canPop: !sheetExpanded.value && !zoomed.value,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) {
          ref.read(fullscreenStateProvider.notifier).reset();
          context.scaffoldMessenger.removeCurrentSnackBar();
          return;
        }

        if (sheetExpanded.value) {
          // Close sheet instead of popping
          await moveSheet(0, context.motionDuration(AppMotion.durationMicro));
          return;
        }

        zoomResetTick.value++;
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: StyledOverlayRegion(
          nightMode: true,
          child: Stack(
            children: [
              // Viewer stage background that fades to reveal the grid during an
              // interactive pull-to-dismiss drag.
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: dismissController,
                  builder: (context, _) {
                    final dy = dismissController.value.clamp(0.0, dismissRange);
                    final progress = (dy / dismissRange).clamp(0.0, 1.0);
                    final alpha =
                        1.0 - (1.0 - AppMotion.dismissMinBackdrop) * progress;
                    return ColoredBox(
                      color: stageColor.withValues(alpha: alpha),
                    );
                  },
                ),
              ),
              Positioned.fill(
                child: Stack(
                  children: [
                    // Main content, translated and gently scaled during an
                    // interactive vertical dismiss drag.
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: dismissController,
                        builder: (context, child) {
                          final dy = dismissController.value;
                          final downProgress =
                              (dy.clamp(0.0, dismissRange) / dismissRange)
                                  .clamp(0.0, 1.0);
                          final scale = context.reducedMotion
                              ? 1.0
                              : 1.0 -
                                    (1.0 - AppMotion.dismissMinScale) *
                                        downProgress;
                          return Transform.translate(
                            offset: Offset(0, dy),
                            child: Transform.scale(scale: scale, child: child),
                          );
                        },
                        child: ListenableBuilder(
                          listenable: controller.canSwipeListenable,
                          builder: (context, _) => PageView.builder(
                            controller: controller.pageController,
                            scrollDirection: isVerticalMode
                                ? Axis.vertical
                                : Axis.horizontal,
                            physics: controller.canSwipeListenable.value
                                ? const _GentlePageScrollPhysics()
                                : const NeverScrollableScrollPhysics(),
                            allowImplicitScrolling: true,
                            onPageChanged: (index) {
                              controller.enableSwipe();
                              zoomed.value = false;
                              zoomResetTick.value++;

                              if (slideshowPlaying.value) {
                                if (!slideshowAdvanceInFlight.value) {
                                  if (slideshowTarget.value == index) {
                                    slideshowTarget.value = null;
                                    if (isVideoPage(index)) stopSlideshow();
                                  } else {
                                    slideshowTarget.value = null;
                                    stopSlideshow();
                                  }
                                }
                              }

                              SchedulerBinding.instance.addPostFrameCallback((
                                timeStamp,
                              ) {
                                if (context.mounted) {
                                  controller.updateCurrentPage(index);
                                  if (postsList.isNotEmpty &&
                                      index < postsList.length) {
                                    currentPostNotifier.value =
                                        postsList[index];
                                  }
                                }
                              });

                              context.scaffoldMessenger.hideCurrentSnackBar();
                              precachePosts(index, loadOriginal);
                            },
                            itemCount: postsList.length,
                            itemBuilder: (context, index) {
                              final post = postsList[index];
                              return ValueListenableBuilder<int>(
                                valueListenable: controller.pageListenable,
                                builder: (context, page, _) {
                                  final widget = PostMedia(
                                    key: ValueKey(
                                      'media_${post.id}_${post.serverId}',
                                    ),
                                    post: post,
                                    isRouteVisible: routeVisible,
                                    isCurrentPage: index == page,
                                    zoomResetSignal: zoomResetTick,
                                    onZoomChanged: (isZoomed) {
                                      zoomed.value = isZoomed;
                                      if (isZoomed) {
                                        controller.disableSwipe();
                                      } else {
                                        controller.enableSwipe();
                                      }
                                    },
                                    onTap: handlePostTap,
                                    onShowDetails: expandSheet,
                                    chromeVisibleListenable:
                                        chromeVisibleNotifier,
                                    onSwipeUp: onSwipeUp,
                                    onSwipeDown: onSwipeDown,
                                    onVerticalDragStart: verticalGesturesActive
                                        ? onVerticalDragStart
                                        : null,
                                    onVerticalDragUpdate: verticalGesturesActive
                                        ? onVerticalDragUpdate
                                        : null,
                                    onVerticalDragEnd: verticalGesturesActive
                                        ? onVerticalDragEnd
                                        : null,
                                    onVerticalDragCancel: verticalGesturesActive
                                        ? onVerticalDragCancel
                                        : null,
                                  );

                                  return HeroMode(
                                    key: ValueKey(
                                      'hero_${post.id}_${post.serverId}',
                                    ),
                                    enabled:
                                        index == page && !context.reducedMotion,
                                    child: RepaintBoundary(child: widget),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    // Slideshow progress. Kept outside the overlay stack so
                    // it stays visible while the chrome is hidden; the play
                    // button in the app bar carries the accessible state.
                    if (slideshowPlaying.value)
                      Positioned(
                        top: MediaQuery.paddingOf(context).top,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: AnimatedBuilder(
                              animation: slideshowAnimator,
                              builder: (context, _) => LinearProgressIndicator(
                                value: slideshowAnimator.value,
                                minHeight: 2,
                                backgroundColor: AppMediaChrome.of(
                                  context,
                                ).track,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    // Overlay UI
                    ValueListenableBuilder<int>(
                      valueListenable: controller.pageListenable,
                      builder: (context, currentPageIndex, child) {
                        final post = postsList.isNotEmpty
                            ? postsList[currentPageIndex]
                            : Post.empty;

                        // The chrome's glass panes share one backdrop read.
                        return GlassBackdropGroup(
                          child: Stack(
                            children: [
                              // Single-finger paging for drags that start on
                              // the artwork. It sits below the chrome so the
                              // buttons keep their own gestures, and above the
                              // media so it joins the gesture arena before the
                              // image's scale recognizer: a fast flick crosses
                              // both recognizers' slop inside one move event,
                              // and the arena hands the gesture to whichever
                              // joined first. A video page owns its controls,
                              // so the layer stands down there.
                              Positioned.fill(
                                child: ValueListenableBuilder<bool>(
                                  valueListenable:
                                      controller.canSwipeListenable,
                                  builder: (context, canSwipe, _) =>
                                      !canSwipe || post.content.isVideo
                                      ? const SizedBox.shrink()
                                      : _PageDragLayer(
                                          pageController:
                                              controller.pageController,
                                          axis: isVerticalMode
                                              ? Axis.vertical
                                              : Axis.horizontal,
                                        ),
                                ),
                              ),
                              // Top app bar
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                child: ListenableBuilder(
                                  listenable: chromeVisibleListenable,
                                  builder: (context, child) => ChromeVisibility(
                                    direction: ChromeHidingDirection.toTop,
                                    glass: true,
                                    visible:
                                        surfaceLanded &&
                                        !isDraggingDismiss.value &&
                                        controller
                                            .overlayShownListenable
                                            .value &&
                                        showAppbar.value,
                                    child: _PostAppBar(
                                      subtitle: post.describeTags,
                                      title: context.t.postCounter(
                                        index: currentPageIndex + 1,
                                        total: postsList.length,
                                      ),
                                      swipeMode: activeSwipeMode.value,
                                      slideshowPlaying: slideshowPlaying.value,
                                      // Vertical paging owns the axis the
                                      // dismiss drag would use, so that mode
                                      // gets an explicit way out instead.
                                      onClose: isVerticalMode
                                          ? () =>
                                                Navigator.of(context).maybePop()
                                          : null,
                                      onToggleSwipeMode: toggleSwipeMode,
                                      onToggleSlideshow: post.content.isVideo
                                          ? null
                                          : toggleSlideshow,
                                    ),
                                  ),
                                ),
                              ),
                              // Bottom toolbox
                              if (!post.content.isVideo)
                                Positioned(
                                  bottom: 0,
                                  left: 0,
                                  right: 0,
                                  child: ListenableBuilder(
                                    listenable: chromeVisibleListenable,
                                    builder: (context, child) => ChromeVisibility(
                                      direction: ChromeHidingDirection.toBottom,
                                      glass: true,
                                      visible:
                                          surfaceLanded &&
                                          !isDraggingDismiss.value &&
                                          controller
                                              .overlayShownListenable
                                              .value &&
                                          !fullscreen,
                                      child: PostToolbox(
                                        key: ValueKey(
                                          'toolbox_${post.id}_${post.serverId}',
                                        ),
                                        post,
                                        onShowDetails: expandSheet,
                                        session: post.serverId,
                                      ),
                                    ),
                                  ),
                                ),
                              // Navigation buttons for desktop
                              if (isLargeScreen && !isVerticalMode)
                                ..._buildNavigationButtons(
                                  context,
                                  controller,
                                  isVerticalMode,
                                  navListenable: navListenable,
                                  surfaceLanded: surfaceLanded,
                                  isDraggingDismiss: isDraggingDismiss,
                                  fullscreen: fullscreen,
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              // Details sheet sits at top level so any future overlay
              // additions don't affect its draggable behavior.
              PostDetailsSheet(
                postNotifier: currentPostNotifier,
                sheetController: sheetController,
                openSize: sheetOpenSize,
                session: session,
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildNavigationButtons(
    BuildContext context,
    PostViewerController controller,
    bool isVerticalMode, {
    required Listenable navListenable,
    required bool surfaceLanded,
    required ValueNotifier<bool> isDraggingDismiss,
    required bool fullscreen,
  }) {
    bool isChromeActive() =>
        surfaceLanded &&
        !isDraggingDismiss.value &&
        controller.overlayShownListenable.value &&
        !fullscreen;

    return [
      Positioned(
        right: 16,
        top: 0,
        bottom: 0,
        child: Center(
          child: ListenableBuilder(
            listenable: navListenable,
            builder: (context, child) => ChromeVisibility(
              visible: !controller.isLastPage && isChromeActive(),
              direction: ChromeHidingDirection.none,
              scale: true,
              child: child!,
            ),
            child: IconButton.filledTonal(
              tooltip: context.t.pagination.next,
              iconSize: 28,
              onPressed: () => controller.nextPage(
                duration: context.motionDuration(AppMotion.durationMedium),
              ),
              icon: Icon(
                isVerticalMode
                    ? Icons.keyboard_arrow_down
                    : Icons.keyboard_arrow_right,
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: 16,
        top: 0,
        bottom: 0,
        child: Center(
          child: ListenableBuilder(
            listenable: navListenable,
            builder: (context, child) => ChromeVisibility(
              visible: !controller.isFirstPage && isChromeActive(),
              direction: ChromeHidingDirection.none,
              scale: true,
              child: child!,
            ),
            child: IconButton.filledTonal(
              tooltip: context.t.pagination.previous,
              iconSize: 28,
              onPressed: () => controller.previousPage(
                duration: context.motionDuration(AppMotion.durationMedium),
              ),
              icon: Icon(
                isVerticalMode
                    ? Icons.keyboard_arrow_up
                    : Icons.keyboard_arrow_left,
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

/// Single-finger paging for drags that start on the artwork.
///
/// The layer sits above the media in hit-test order, so it joins the gesture
/// arena before [InteractiveViewer]'s scale recognizer: a fast flick crosses
/// both recognizers' slop inside one move event, and the arena hands the
/// gesture to whichever joined first. Driving the scroll position from here
/// keeps paging reliable at every flick speed. Pinch still zooms: the
/// recognizer rejects itself the moment a second pointer arrives, and the
/// layer is unmounted entirely while a zoom is in effect.
class _PageDragLayer extends StatefulWidget {
  const _PageDragLayer({required this.pageController, required this.axis});

  final PageController pageController;
  final Axis axis;

  @override
  State<_PageDragLayer> createState() => _PageDragLayerState();
}

class _PageDragLayerState extends State<_PageDragLayer> {
  Drag? _drag;

  ScrollPositionWithSingleContext get _position =>
      widget.pageController.position as ScrollPositionWithSingleContext;

  @override
  void dispose() {
    // The layer can unmount mid-drag (zooming takes the page to
    // NeverScrollable, which drops the recognizers): cancel so the position
    // is not left scrolling under a recognizer that is gone.
    _drag?.cancel();
    _drag = null;
    super.dispose();
  }

  /// The position ended the drag itself (another activity took over).
  void _onDragCanceled() {
    _drag = null;
  }

  @override
  Widget build(BuildContext context) {
    void onStart(DragStartDetails details) {
      if (!widget.pageController.hasClients) return;
      _drag = _position.drag(details, _onDragCanceled);
    }

    void onUpdate(DragUpdateDetails details) => _drag?.update(details);

    void onEnd(DragEndDetails details) => _drag?.end(details);

    void onCancel() => _drag?.cancel();

    final gestures = <Type, GestureRecognizerFactory>{};
    if (widget.axis == Axis.vertical) {
      gestures[SinglePointerVerticalDragRecognizer] =
          GestureRecognizerFactoryWithHandlers<
            SinglePointerVerticalDragRecognizer
          >(SinglePointerVerticalDragRecognizer.new, (instance) {
            instance
              ..onStart = onStart
              ..onUpdate = onUpdate
              ..onEnd = onEnd
              ..onCancel = onCancel;
          });
    } else {
      gestures[SinglePointerHorizontalDragRecognizer] =
          GestureRecognizerFactoryWithHandlers<
            SinglePointerHorizontalDragRecognizer
          >(SinglePointerHorizontalDragRecognizer.new, (instance) {
            instance
              ..onStart = onStart
              ..onUpdate = onUpdate
              ..onEnd = onEnd
              ..onCancel = onCancel;
          });
    }

    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: gestures,
    );
  }
}

class _PostAppBar extends StatelessWidget {
  const _PostAppBar({
    required this.title,
    required this.subtitle,
    required this.swipeMode,
    required this.slideshowPlaying,
    required this.onToggleSwipeMode,
    this.onToggleSlideshow,
    this.onClose,
  });

  final String title;
  final String subtitle;
  final SwipeMode swipeMode;
  final bool slideshowPlaying;
  final VoidCallback onToggleSwipeMode;

  /// Null on video posts: the slideshow pauses there rather than advancing
  /// in the middle of playback.
  final VoidCallback? onToggleSlideshow;

  /// Null while the dismiss drag is on offer; vertical paging takes that
  /// axis, so the close control replaces it.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final chrome = AppMediaChrome.of(context);
    final textTheme = context.theme.textTheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final titleStyle = textTheme.titleMedium?.copyWith(
      // The lightest weight the bundle ships: Geist has no thin, and the
      // counter has to stay quiet over the artwork.
      fontWeight: AppTypography.regular,
      color: chrome.foreground,
    );
    final subtitleStyle = textTheme.labelSmall?.copyWith(
      color: chrome.foreground,
    );
    final titleHeight =
        textScaler.scale(titleStyle?.fontSize ?? 16) *
        (titleStyle?.height ?? 1.5);
    final subtitleHeight =
        textScaler.scale(subtitleStyle?.fontSize ?? 11) *
        (subtitleStyle?.height ?? 1.45);
    // Every capsule takes the height of the tallest one: a control with its
    // inset, or the two text lines with theirs, measured from the scaled type
    // so a large font grows the bar instead of clipping it.
    final barHeight = max(
      DesignTokens.controlHeightMin + DesignTokens.spacingXs * 2,
      (titleHeight + subtitleHeight + DesignTokens.spacingSm * 2)
          .ceilToDouble(),
    );
    final capsule = BorderRadius.all(Radius.circular(barHeight / 2));
    final viewPadding = MediaQuery.viewPaddingOf(context);

    // Each part of the bar is its own capsule of glass, so the artwork shows
    // between them instead of under one slab. The status bar keeps a short
    // shade of its own, so the system icons stay legible over bright art.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The shade is the one part of the bar that is not glass, so it
        // follows the glass fade by hand.
        Builder(
          builder: (context) => Opacity(
            opacity: GlassOpacity.of(context),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [chrome.scrim, chrome.scrim.withValues(alpha: 0)],
                ),
              ),
              child: SizedBox(height: viewPadding.top + DesignTokens.spacingXs),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            left: viewPadding.left + DesignTokens.spacingSm,
            right: viewPadding.right + DesignTokens.spacingSm,
          ),
          child: IconTheme.merge(
            data: IconThemeData(color: chrome.foreground),
            child: Row(
              children: [
                MediaGlass(
                  borderRadius: capsule,
                  child: SizedBox.square(
                    dimension: barHeight,
                    child: Center(child: BackButton(color: chrome.foreground)),
                  ),
                ),
                const SizedBox(width: DesignTokens.spacingSm),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: MediaGlass(
                      borderRadius: capsule,
                      child: Container(
                        height: barHeight,
                        padding: const EdgeInsets.symmetric(
                          horizontal: DesignTokens.spacingMd,
                        ),
                        alignment: AlignmentDirectional.centerStart,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, maxLines: 1, style: titleStyle),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: subtitleStyle,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: DesignTokens.spacingSm),
                MediaGlass(
                  borderRadius: capsule,
                  child: Container(
                    height: barHeight,
                    padding: const EdgeInsets.symmetric(
                      horizontal: DesignTokens.spacingXs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (onClose != null)
                          IconButton(
                            tooltip: MaterialLocalizations.of(
                              context,
                            ).closeButtonTooltip,
                            onPressed: onClose,
                            icon: const Icon(Icons.close),
                          ),
                        IconButton(
                          tooltip: swipeMode == SwipeMode.vertical
                              ? context.t.viewer.swipeModeVertical
                              : context.t.viewer.swipeModeHorizontal,
                          onPressed: onToggleSwipeMode,
                          icon: Icon(
                            swipeMode == SwipeMode.vertical
                                ? Icons.swap_vert
                                : Icons.swap_horiz,
                          ),
                        ),
                        if (onToggleSlideshow != null)
                          IconButton(
                            tooltip: slideshowPlaying
                                ? context.t.viewer.stopSlideshow
                                : context.t.viewer.startSlideshow,
                            onPressed: onToggleSlideshow,
                            icon: Icon(
                              slideshowPlaying
                                  ? Icons.pause_circle_outline
                                  : Icons.play_circle_outline,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// PageView physics that requires a more deliberate gesture before
/// committing a page change, mitigating the user complaint that the
/// default `PageScrollPhysics` page-flips on the slightest soft swipe
/// while browsing posts.
///
/// Two thresholds, both higher than the framework default:
///
/// * **Distance**: a slow drag-release commits to the next page only
///   when the user has crossed [_commitThreshold] (60 %) of the page
///   width. Default `PageScrollPhysics` uses `roundToDouble()` which
///   commits at 50 %.
/// * **Velocity**: a fling commits regardless of distance only when
///   the release velocity exceeds [_flingVelocity] (400 px/s). Default
///   `Tolerance.velocity` is roughly 20–50 px/s, so even a barely
///   perceptible flick used to commit a page change.
class _GentlePageScrollPhysics extends PageScrollPhysics {
  const _GentlePageScrollPhysics({super.parent});

  /// Fraction of the page width past which a low-velocity drag commits
  /// to the adjacent page. Below this fraction, the drag snaps back to
  /// the page the user came from.
  static const double _commitThreshold = 0.6;

  /// Release velocity (px/s) past which a fling commits to the next
  /// page regardless of drag distance.
  static const double _flingVelocity = 400;

  /// Stiff, slightly under-damped spring used for the page-snap
  /// animation. Tuned so the simulation settles in roughly 80 ms instead
  /// of the framework default (~280 ms).
  ///
  /// User report (2.0.14): "the swipe gesture is done, I swipe and
  /// release my finger. but the animation isn't done immediately. the
  /// content is like almost 90 % loaded but animation still not done.
  /// but user will be doing another gesture like swipe up, because in
  /// their eyes it's already done. ... that make any gesture is
  /// considered as swipe left or right gesture."
  ///
  /// Diagnosis: while the snap is animating, [Scrollable] is in a
  /// [BallisticScrollActivity]. As soon as the user touches down (even
  /// before they move) the drag recognizer's `_handleDragDown` fires,
  /// holds the ballistic, and the [HorizontalDragGestureRecognizer] is
  /// immediately a contender for the next motion. Any horizontal jitter
  /// at the start of the follow-up gesture wins the arena and the page
  /// continues animating from the frozen position. Shortening the snap
  /// to ~80 ms (essentially imperceptible) collapses the window for
  /// follow-up gesture confusion.
  ///
  /// `mass = 0.3, stiffness = 800` → ω = √(k/m) ≈ 51.6 rad/s; with
  /// damping ratio 0.95 the simulation reaches the tolerance band in
  /// roughly 4/ω ≈ 80 ms.
  static final SpringDescription _snapSpring = AppMotion.springSnappy;

  /// Permissive tolerance so the spring simulation declares "done" once
  /// it is within ~3 px / 5 px·s of the target, far sooner than the
  /// framework default (~0.4 px / ~20 px·s) which keeps the simulation
  /// alive past the point any human could perceive motion. Combined
  /// with [_snapSpring], the simulation effectively terminates within
  /// 60–80 ms of release.
  static const Tolerance _snapTolerance = Tolerance(
    distance: 3.0,
    velocity: 5.0,
  );

  @override
  SpringDescription get spring => _snapSpring;

  @override
  _GentlePageScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _GentlePageScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    // Defer to the parent at the scroll-extent edges (overscroll glow,
    // bounce-back, etc.), we only want to override the page-snap
    // decision in the middle of the scrollable.
    if ((velocity <= 0.0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0.0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }

    final pageWidth = position.viewportDimension;
    final currentPagePosition = position.pixels / pageWidth;
    final currentFloor = currentPagePosition.floorToDouble();
    final fractionPastFloor = currentPagePosition - currentFloor;

    final double targetPage;
    if (velocity > _flingVelocity) {
      // Deliberate fling forward.
      targetPage = currentFloor + 1;
    } else if (velocity < -_flingVelocity) {
      // Deliberate fling backward.
      targetPage = currentFloor;
    } else if (fractionPastFloor >= _commitThreshold) {
      // Slow drag past the commit threshold: commit forward.
      targetPage = currentFloor + 1;
    } else {
      // Slow drag short of the commit threshold: snap back.
      targetPage = currentFloor;
    }

    final targetPixels = targetPage * pageWidth;
    if (targetPixels == position.pixels) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      targetPixels,
      velocity,
      tolerance: _snapTolerance,
    );
  }
}
