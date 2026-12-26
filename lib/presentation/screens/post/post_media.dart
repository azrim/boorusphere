import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/app_lock/app_lock_state.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/provider/cache.dart';
import 'package:boorusphere/presentation/provider/fullscreen_state.dart';
import 'package:boorusphere/presentation/provider/settings/content_setting_state.dart';
import 'package:boorusphere/presentation/screens/post/hooks/video_post.dart';
import 'package:boorusphere/presentation/screens/post/post_placeholder_image.dart';
import 'package:boorusphere/presentation/screens/post/post_toolbox.dart';
import 'package:boorusphere/presentation/screens/post/quickbar.dart';
import 'package:boorusphere/presentation/theme/app_haptics.dart';
import 'package:boorusphere/presentation/theme/app_media_chrome.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/entity/content.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/images.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/utils/gestures/single_pointer_vertical_drag_recognizer.dart';
import 'package:boorusphere/presentation/utils/hooks/markmayneedrebuild.dart';
import 'package:boorusphere/presentation/widgets/media_glass.dart';
import 'package:boorusphere/presentation/widgets/motion/chrome_visibility.dart';
import 'package:boorusphere/utils/extensions/string.dart';
import 'package:boorusphere/utils/url_validator.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassBackdropGroup;
import 'package:url_launcher/url_launcher_string.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';

/// Clamps a zoomed [InteractiveViewer] transform so panning stays flush with the
/// fitted artwork rectangle inside [viewport] without exposing letterbox/pillarbox
/// margins.
@visibleForTesting
Matrix4 clampZoomMatrix(Matrix4 matrix, Size viewport, double aspectRatio) {
  if (viewport.isEmpty) return matrix.clone();
  final s = matrix.getMaxScaleOnAxis();
  if (s <= 1.001) return Matrix4.identity();

  final effectiveRatio = aspectRatio > 0 ? aspectRatio : viewport.aspectRatio;
  final double fittedW;
  final double fittedH;
  if (effectiveRatio > viewport.aspectRatio) {
    fittedW = viewport.width;
    fittedH = viewport.width / effectiveRatio;
  } else {
    fittedH = viewport.height;
    fittedW = viewport.height * effectiveRatio;
  }

  final padX = (viewport.width - fittedW) / 2;
  final padY = (viewport.height - fittedH) / 2;

  var tx = matrix.storage[12];
  var ty = matrix.storage[13];

  if (fittedW * s <= viewport.width) {
    tx = (viewport.width - viewport.width * s) / 2;
  } else {
    final minTx = viewport.width - (padX + fittedW) * s;
    final maxTx = -padX * s;
    tx = tx.clamp(minTx, maxTx);
  }

  if (fittedH * s <= viewport.height) {
    ty = (viewport.height - viewport.height * s) / 2;
  } else {
    final minTy = viewport.height - (padY + fittedH) * s;
    final maxTy = -padY * s;
    ty = ty.clamp(minTy, maxTy);
  }

  return matrix.clone()
    ..storage[12] = tx
    ..storage[13] = ty;
}

/// Dispatches a [Post] to the widget that renders its media kind.
///
/// This is the single seam the post viewer talks to: it owns the
/// `PostType` dispatch and forwards the union of gesture callbacks the
/// viewer cares about. The concrete renderers ([_PostImage], [_PostVideo],
/// [_PostUnknown]) are private to this library so the kind-specific
/// details stay encapsulated behind the seam.
class PostMedia extends StatelessWidget {
  const PostMedia({
    super.key,
    required this.post,
    this.onZoomChanged,
    this.onTap,
    this.onShowDetails,
    this.onSwipeUp,
    this.onSwipeDown,
    this.onVerticalDragStart,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.onVerticalDragCancel,
    this.zoomResetSignal,
    this.isRouteVisible = true,
    this.isCurrentPage,
    this.chromeVisibleListenable,
  });

  final Post post;

  /// Called whenever the rendered image transitions between resting (scale
  /// == 1) and zoomed-in (scale > 1) states.
  final ValueChanged<bool>? onZoomChanged;

  /// Fired on a single-finger tap while the image is at rest (scale == 1).
  final VoidCallback? onTap;

  /// Wired by the post viewer to expand the details sheet.
  final VoidCallback? onShowDetails;

  /// Single-finger swipe-up (fast fling) fallback handler.
  final VoidCallback? onSwipeUp;

  /// Single-finger swipe-down (fast fling) fallback handler.
  final VoidCallback? onSwipeDown;

  /// Interactive single-pointer vertical drag callbacks for pull-to-dismiss
  /// and swipe-up-to-details gestures.
  final VoidCallback? onVerticalDragStart;
  final ValueChanged<double>? onVerticalDragUpdate;
  final ValueChanged<double>? onVerticalDragEnd;
  final VoidCallback? onVerticalDragCancel;

  /// Fires when the viewer wants the image back at fit-to-screen.
  final Listenable? zoomResetSignal;

  /// Whether the route showing this media is the one on screen.
  final bool isRouteVisible;

  /// Whether this page is currently active in the viewer. When omitted, video
  /// activation falls back to the enclosing [HeroMode] state.
  final bool? isCurrentPage;

  /// Shared chrome visibility controlled by the parent viewer.
  final ValueListenable<bool>? chromeVisibleListenable;

  @override
  Widget build(BuildContext context) {
    return switch (post.content.type) {
      PostType.photo || PostType.gif => _PostImage(
        post: post,
        onZoomChanged: onZoomChanged,
        onTap: onTap,
        onSwipeUp: onSwipeUp,
        onSwipeDown: onSwipeDown,
        onVerticalDragStart: onVerticalDragStart,
        onVerticalDragUpdate: onVerticalDragUpdate,
        onVerticalDragEnd: onVerticalDragEnd,
        onVerticalDragCancel: onVerticalDragCancel,
        zoomResetSignal: zoomResetSignal,
      ),
      PostType.video => _PostVideo(
        post: post,
        onTap: onTap,
        onShowDetails: onShowDetails,
        onSwipeUp: onSwipeUp,
        onSwipeDown: onSwipeDown,
        onVerticalDragStart: onVerticalDragStart,
        onVerticalDragUpdate: onVerticalDragUpdate,
        onVerticalDragEnd: onVerticalDragEnd,
        onVerticalDragCancel: onVerticalDragCancel,
        isRouteVisible: isRouteVisible,
        isCurrentPage: isCurrentPage,
        chromeVisibleListenable: chromeVisibleListenable,
      ),
      _ => _PostUnknown(
        post: post,
        onSwipeUp: onSwipeUp,
        onSwipeDown: onSwipeDown,
        onVerticalDragStart: onVerticalDragStart,
        onVerticalDragUpdate: onVerticalDragUpdate,
        onVerticalDragEnd: onVerticalDragEnd,
        onVerticalDragCancel: onVerticalDragCancel,
      ),
    };
  }
}

/// Hoisted out of `build` so we don't allocate one [ImageFilter] per
/// repaint while the user is zooming or scrolling.
final ImageFilter _kExplicitBlur = ImageFilter.blur(
  sigmaX: 5,
  sigmaY: 5,
  tileMode: TileMode.decal,
);

/// How long the video chrome waits for the platform to answer `initialize`
/// before it admits this post is not going to play. A platform that accepts
/// the request and then stays silent never throws, so without a bound the
/// loader has no terminal state and no retry to offer.
const Duration _kVideoSetupTimeout = Duration(seconds: 30);

/// The same bound for the image download, which has no timeout of its own.
/// Every received byte re-arms it, so it only fires on a connection that went
/// quiet — never on a large file moving slowly.
const Duration _kImageStallTimeout = Duration(seconds: 30);

class _PostImage extends HookConsumerWidget {
  const _PostImage({
    required this.post,
    this.onZoomChanged,
    this.onTap,
    this.onSwipeUp,
    this.onSwipeDown,
    this.onVerticalDragStart,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.onVerticalDragCancel,
    this.zoomResetSignal,
  });

  final Post post;
  final void Function(bool isZoomed)? onZoomChanged;
  final VoidCallback? onTap;
  final VoidCallback? onSwipeUp;
  final VoidCallback? onSwipeDown;
  final VoidCallback? onVerticalDragStart;
  final ValueChanged<double>? onVerticalDragUpdate;
  final ValueChanged<double>? onVerticalDragEnd;
  final VoidCallback? onVerticalDragCancel;
  final Listenable? zoomResetSignal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contentSetting = ref.watch(contentSettingStateProvider);
    final shouldBlurExplicit =
        contentSetting.blurExplicit && !contentSetting.blurTimelineOnly;
    final imageUrl = useMemoized(
      () => contentSetting.loadOriginal ? post.originalFile : post.content.url,
      [post.originalFile, post.content.url, contentSetting.loadOriginal],
    );
    final headers = ref.watch(
      postHeadersFactoryProvider(postHeadersKeyOf(post, mediaUrl: imageUrl)),
    );
    final headerSignature = postHeadersSignature(headers);
    final isBlur = useState(post.rating.isExplicit && shouldBlurExplicit);
    final transformController = useTransformationController();
    final zoomAnimator = useAnimationController(
      duration: context.motionDuration(AppMotion.durationMedium),
    );
    final zoomTween = useRef<Matrix4Tween?>(null);
    final zoomCurve = useRef<Curve>(AppMotion.curveSpringSoft);
    final zoomTargetScale = useRef<double>(1.0);
    final wasZoomed = useRef(false);
    // Zoom is a threshold, not a continuous value. The transform controller
    // notifies on every frame of a pinch or pan, while the gesture surface only
    // changes when the image crosses in or out of a zoom.
    final zoomedNotifier = useMemoized(() => ValueNotifier<bool>(false));
    final activePointers = useRef(0);
    final tapPosition = useRef(Offset.zero);
    final viewportSize = useRef<Size?>(null);
    final isClamping = useRef(false);
    final retryNonce = useState(0);
    final createdAt = useState(DateTime.now().millisecondsSinceEpoch);
    // Only the status pill reads the load state, so it lives in a notifier:
    // rebuilding the zoomable image subtree on every progress tick is wasted
    // work while a large sample downloads.
    final loadState = useMemoized(_LoadStateNotifier.new);
    useEffect(() => loadState.dispose, [loadState]);

    final deviceRatio = MediaQuery.sizeOf(context).aspectRatio;
    final imageRatio = post.aspectRatio;
    final scaleRatio = deviceRatio < imageRatio
        ? imageRatio / deviceRatio
        : deviceRatio / imageRatio;

    useEffect(() {
      void onTransformChange() {
        final scale = transformController.value.getMaxScaleOnAxis();
        if (!isClamping.value && scale > 1.001) {
          final size = viewportSize.value;
          if (size != null && !size.isEmpty) {
            final clamped = clampZoomMatrix(
              transformController.value,
              size,
              post.aspectRatio,
            );
            final dx =
                (clamped.storage[12] - transformController.value.storage[12])
                    .abs();
            final dy =
                (clamped.storage[13] - transformController.value.storage[13])
                    .abs();
            if (dx > 0.5 || dy > 0.5) {
              isClamping.value = true;
              transformController.value = clamped;
              isClamping.value = false;
            }
          }
        }
        final zoomed = scale > 1.01;
        if (zoomed != wasZoomed.value) {
          wasZoomed.value = zoomed;
          zoomedNotifier.value = zoomed;
          onZoomChanged?.call(zoomed);
        }
      }

      transformController.addListener(onTransformChange);
      return () => transformController.removeListener(onTransformChange);
    }, [transformController, zoomedNotifier]);

    useEffect(() => zoomedNotifier.dispose, [zoomedNotifier]);

    // One listener owns the transform for every zoom animation. A listener
    // registered per animation used to outlive its animation when a second
    // request interrupted the first: the interrupted `await forward()` never
    // completes (a canceled ticker future does not resolve), so its cleanup
    // never ran and the stale tween kept writing on every later zoom.
    useEffect(() {
      void onTick() {
        final tween = zoomTween.value;
        if (tween != null) {
          final t = zoomCurve.value.transform(zoomAnimator.value);
          var next = tween.transform(t);
          final size = viewportSize.value;
          if (zoomTargetScale.value > 1.0 && size != null && !size.isEmpty) {
            next = clampZoomMatrix(next, size, post.aspectRatio);
          }
          transformController.value = next;
        }
      }

      zoomAnimator.addListener(onTick);
      return () => zoomAnimator.removeListener(onTick);
    }, [zoomAnimator, transformController]);

    // Back while zoomed returns the image to fit-to-screen instead of
    // leaving the viewer, matching the platform photo-viewer model.
    final resetSignal = zoomResetSignal;
    useEffect(() {
      if (resetSignal == null) return null;

      void resetZoom() {
        final current = transformController.value.clone();
        if (current.getMaxScaleOnAxis() <= 1.01) {
          zoomAnimator.stop();
          zoomTween.value = null;
          zoomTargetScale.value = 1.0;
          onZoomChanged?.call(false);
          return;
        }

        zoomAnimator.duration = context.motionDuration(
          AppMotion.durationMedium,
        );
        zoomTargetScale.value = 1.0;
        zoomCurve.value = AppMotion.curveEnter;
        zoomTween.value = Matrix4Tween(begin: current, end: Matrix4.identity());
        zoomAnimator.forward(from: 0);
      }

      resetSignal.addListener(resetZoom);
      return () => resetSignal.removeListener(resetZoom);
    }, [resetSignal, transformController, zoomAnimator]);

    // The local copy the media cache holds for this URL, if any. A hit skips
    // the network widget entirely; a miss falls back to it and adopts the
    // image cache's bytes into the media cache once painted so the next view
    // is local without pulling the file twice.
    final cachedFile = useState<File?>(null);
    final probeDone = useState(false);
    final adoptedAfterPaint = useRef(false);
    final adoptingInFlight = useRef(false);
    // The URL this build wants. A lookup waits behind other cache operations
    // and can answer after the page moved to another URL; the current value
    // is kept here so stale probes are dropped.
    final wantedUrl = useRef<String?>(null);
    wantedUrl.value = imageUrl;

    // These hooks live above `probeDone` / `firstFrameSeen` because the
    // `useEffect` below cancels its subscription and checks `firstFrameSeen`
    // before switching a pre-mounted page from the network widget to a file
    // that precache just committed.
    final stallTimer = useRef<Timer?>(null);
    final firstFrameSeen = useRef(false);

    useEffect(() {
      cachedFile.value = null;
      probeDone.value = false;
      adoptedAfterPaint.value = false;
      adoptingInFlight.value = false;
      var cancelled = false;
      final cache = ref.read(mediaCacheProvider);
      final url = imageUrl;

      Future<void> adoptIfCommitted() async {
        if (cancelled ||
            cachedFile.value != null ||
            firstFrameSeen.value ||
            wantedUrl.value != url) {
          return;
        }
        File? hit;
        try {
          hit = await cache.lookup(url).timeout(const Duration(seconds: 2));
        } on Object catch (_) {}
        if (cancelled ||
            hit == null ||
            !context.mounted ||
            wantedUrl.value != url ||
            cachedFile.value != null ||
            firstFrameSeen.value) {
          return;
        }
        cachedFile.value = hit;
        probeDone.value = true;
      }

      final storedSub = cache.onStored.listen((storedUrl) {
        if (storedUrl == url) {
          unawaited(adoptIfCommitted());
        }
      });

      Future<void> probe() async {
        File? hit;
        try {
          hit = await cache.lookup(url).timeout(const Duration(seconds: 2));
          if (hit == null && !cancelled) {
            hit = await cache
                .adoptFromImageCache(url)
                .timeout(const Duration(seconds: 2));
          }
        } on Object catch (_) {}
        if (cancelled || !context.mounted || wantedUrl.value != url) {
          return;
        }
        cachedFile.value = hit;
        probeDone.value = true;
      }

      unawaited(probe());
      return () {
        cancelled = true;
        unawaited(storedSub.cancel());
      };
    }, [imageUrl, retryNonce.value]);

    // Moves the painted network image into the media cache for future visits
    // while leaving the active CachedNetworkImage mounted so its already
    // decoded frame stays on screen without a blank flash or a second decode.
    Future<void> adoptPaintedImage() async {
      if (adoptedAfterPaint.value || adoptingInFlight.value) return;
      adoptingInFlight.value = true;
      final cache = ref.read(mediaCacheProvider);
      final url = imageUrl;
      try {
        final adopted = await cache.adoptFromImageCache(url);
        if (adopted != null || await cache.lookup(url) != null) {
          adoptedAfterPaint.value = true;
        }
      } on Object catch (_) {
      } finally {
        adoptingInFlight.value = false;
      }
    }

    // The load state is only about the resource it last reported, so a new URL
    // must not inherit the previous one's verdict.
    //
    // A request that stops answering never becomes a failure on its own — a
    // server can hold the connection open and send nothing — so the watch gives
    // the pill a terminal state to fall back to. Every received byte re-arms it,
    // which means only silence trips it, never a large file moving slowly.
    //
    // `firstFrameSeen` ends the loading phase for good. Once the image is on
    // screen, the network widget keeps calling the progress builder to fade its
    // own indicator out — and for an animated image it does so once per frame,
    // because every frame is a rebuild. Those calls carry no real progress, so
    // without the latch they re-open `loading` on top of a fully painted post.
    void armStallWatch() {
      stallTimer.value?.cancel();
      stallTimer.value = Timer(_kImageStallTimeout, () {
        if (loadState.value case _PostImageLoading()) {
          loadState.schedule(const _PostImageLoadState.failed());
        }
      });
    }

    void beginLoad({bool immediate = false}) {
      firstFrameSeen.value = false;
      const loading = _PostImageLoadState.loading(null);
      if (immediate) {
        loadState.setNow(loading);
      } else {
        loadState.schedule(loading);
      }
      armStallWatch();
    }

    useEffect(() {
      beginLoad();
      return () => stallTimer.value?.cancel();
    }, [imageUrl]);

    useEffect(() {
      if (!firstFrameSeen.value && cachedFile.value == null) {
        adoptedAfterPaint.value = false;
        beginLoad();
      }
      return null;
    }, [headerSignature]);

    Future<void> retryLoad() async {
      final url = imageUrl;
      final previousFile = cachedFile.value;
      cachedFile.value = null;
      probeDone.value = false;
      adoptedAfterPaint.value = false;
      beginLoad(immediate: true);

      if (previousFile != null) {
        await FileImage(previousFile).evict();
      }
      try {
        await BooruCacheManager.instance.removeFile(url);
        await CachedNetworkImageProvider(
          url,
          minimumGifFrameDuration: kCodecGifFrameDuration,
        ).evict();
      } on Object catch (_) {}
      try {
        await ref
            .read(mediaCacheProvider)
            .remove(url)
            .timeout(const Duration(seconds: 2), onTimeout: () {});
      } on Object catch (_) {}

      if (!context.mounted || wantedUrl.value != url) return;
      retryNonce.value += 1;
    }

    void cancelZoomAnimation() {
      if (zoomAnimator.isAnimating) {
        zoomAnimator.stop();
        zoomTween.value = null;
      }
    }

    void handleDoubleTap() {
      final wasAnimating = zoomAnimator.isAnimating;
      if (wasAnimating) {
        zoomAnimator.stop();
      }

      final current = transformController.value.clone();
      final currentScale = current.getMaxScaleOnAxis();
      final zoomOut = wasAnimating
          ? zoomTargetScale.value > 1.01
          : currentScale > 1.01;
      final targetScale = zoomOut ? 1.0 : max(2.0, scaleRatio);
      zoomTargetScale.value = targetScale;

      final tap = tapPosition.value;
      final rawTarget = targetScale == 1.0
          ? Matrix4.identity()
          : (Matrix4.identity()
              ..translateByDouble(tap.dx, tap.dy, 0, 1)
              ..scaleByDouble(targetScale, targetScale, targetScale, 1)
              ..translateByDouble(-tap.dx, -tap.dy, 0, 1));
      final size = viewportSize.value;
      final target = targetScale == 1.0 || size == null || size.isEmpty
          ? rawTarget
          : clampZoomMatrix(rawTarget, size, post.aspectRatio);

      zoomAnimator.duration = context.motionDuration(AppMotion.durationMedium);
      zoomCurve.value = targetScale == 1.0
          ? AppMotion.curveEnter
          : context.motionCurve(AppMotion.curveSpringSoft);
      zoomTween.value = Matrix4Tween(begin: current, end: target);
      zoomAnimator.forward(from: 0);
    }

    // Pinch-to-zoom precedence over PageView's horizontal swipe.
    //
    // PageView's built-in `HorizontalDragGestureRecognizer` does NOT
    // self-reject on multi-touch (only the single-pointer vertical
    // recognizer below does). So when the user starts a pinch with two
    // fingers, finger 1's slight horizontal motion can claim the arena
    // before [InteractiveViewer]'s [ScaleGestureRecognizer] is given a
    // chance, and the page swipes instead of zooming.
    //
    // The [Listener] tracks active pointer count synchronously at the
    // engine level (Listener observes pointer events regardless of
    // arena outcome). The moment a second pointer lands, we force-fire
    // `onZoomChanged(true)` which flips `controller.canSwipeListenable`
    // to false in the post viewer; the wrapping `ListenableBuilder`
    // rebuilds [PageView] with [NeverScrollableScrollPhysics];
    // [Scrollable] re-runs `_updatePosition()` on `didUpdateWidget`,
    // recreating the position and cancelling any in-flight horizontal
    // drag. The arena is then free for [ScaleGestureRecognizer] to win
    // pinch-zoom uncontested.
    //
    // On the way out (last finger up), if the user did not actually end
    // up zoomed (scale stayed at 1, e.g. a two-finger tap that never
    // resolved into a pinch), we re-enable swipe by firing
    // `onZoomChanged(false)`. If the user IS still zoomed, the
    // [transformController] listener has already kept `wasZoomed` true
    // and we leave swipe disabled.
    void handlePointerDown(PointerDownEvent _) {
      activePointers.value += 1;
      if (activePointers.value >= 2) {
        cancelZoomAnimation();
        if (!wasZoomed.value) {
          onZoomChanged?.call(true);
        }
      }
    }

    void handlePointerLeave(PointerEvent _) {
      activePointers.value = (activePointers.value - 1).clamp(0, 1 << 16);
      if (activePointers.value == 0) {
        final scale = transformController.value.getMaxScaleOnAxis();
        final actuallyZoomed = scale > 1.01;
        if (!actuallyZoomed) {
          onZoomChanged?.call(false);
        }
      }
    }

    return RepaintBoundary(
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: handlePointerDown,
        onPointerUp: handlePointerLeave,
        onPointerCancel: handlePointerLeave,
        child: Stack(
          alignment: Alignment.center,
          fit: StackFit.passthrough,
          children: [
            Hero(
              tag: post.viewId,
              curve: context.motionCurve(AppMotion.curveSpringSoft),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  viewportSize.value = constraints.biggest;
                  return InteractiveViewer(
                    transformationController: transformController,
                    maxScale: scaleRatio * 5,
                    minScale: 1,
                    panEnabled: !isBlur.value,
                    scaleEnabled: !isBlur.value,
                    onInteractionStart: (_) => cancelZoomAnimation(),
                    // The image is the screen's content; without a label the only
                    // thing a screen reader found here was the chrome around it.
                    child: Semantics(
                      image: true,
                      label: post.describeTags.isEmpty
                          ? '#${post.id}'
                          : post.describeTags,
                      child: !probeDone.value
                          ? PostPlaceholderImage(
                              post: post,
                              shouldBlur: isBlur.value,
                              headers: headers,
                            )
                          : cachedFile.value != null
                          ? Builder(
                              builder: (context) {
                                final image = Image.file(
                                  cachedFile.value!,
                                  key: ValueKey(
                                    'postFile_${cachedFile.value!.path}_${retryNonce.value}',
                                  ),
                                  fit: BoxFit.contain,
                                  width: double.infinity,
                                  height: double.infinity,
                                  frameBuilder: (context, child, frame, _) {
                                    if (frame == null) {
                                      return PostPlaceholderImage(
                                        post: post,
                                        shouldBlur: isBlur.value,
                                        headers: headers,
                                      );
                                    }
                                    stallTimer.value?.cancel();
                                    firstFrameSeen.value = true;
                                    loadState.schedule(
                                      const _PostImageLoadState.completed(),
                                    );
                                    return child;
                                  },
                                  errorBuilder: (_, _, _) {
                                    stallTimer.value?.cancel();
                                    loadState.schedule(
                                      const _PostImageLoadState.failed(),
                                    );
                                    return PostPlaceholderImage(
                                      post: post,
                                      shouldBlur: isBlur.value,
                                      headers: headers,
                                    );
                                  },
                                );
                                return isBlur.value
                                    ? ImageFiltered(
                                        imageFilter: _kExplicitBlur,
                                        child: image,
                                      )
                                    : image;
                              },
                            )
                          : CachedNetworkImage(
                              key: ValueKey(
                                'postImage_${post.viewId}_${contentSetting.loadOriginal}_${retryNonce.value}_${headerSignature}_${createdAt.value}',
                              ),
                              imageUrl: imageUrl,
                              httpHeaders: headers,
                              fit: BoxFit.contain,
                              // A cache hit still shows the placeholder while the bytes decode.
                              disablePlaceholderOnCacheHit: false,
                              minimumGifFrameDuration: kCodecGifFrameDuration,
                              imageBuilder: (context, provider) {
                                stallTimer.value?.cancel();
                                firstFrameSeen.value = true;
                                loadState.schedule(
                                  const _PostImageLoadState.completed(),
                                );
                                // Moves the stored bytes to the media cache for
                                // future visits without tearing down this image.
                                unawaited(adoptPaintedImage());
                                // The network widget builds its own image from the same
                                // provider object handed to this builder, so both resolve
                                // to one cache entry and one decode. Sizing that internal
                                // image (`memCacheWidth`/`memCacheHeight`) would put it
                                // behind a different key: a second, wasted decode of the
                                // same bytes. This one stays at the file's resolution
                                // because `InteractiveViewer` can scale past the screen.
                                final image = Image(
                                  image: provider,
                                  fit: BoxFit.contain,
                                  width: double.infinity,
                                  height: double.infinity,
                                );
                                return isBlur.value
                                    ? ImageFiltered(
                                        imageFilter: _kExplicitBlur,
                                        child: image,
                                      )
                                    : image;
                              },
                              progressIndicatorBuilder: (context, url, progress) {
                                // Only the real download phase reaches here: once a frame
                                // has been painted, later calls are the fade-out pass.
                                if (!firstFrameSeen.value) {
                                  // Bytes moved, so the watch starts again from now.
                                  armStallWatch();
                                  loadState.schedule(
                                    _PostImageLoadState.loading(
                                      progress.progress,
                                    ),
                                  );
                                }
                                return PostPlaceholderImage(
                                  post: post,
                                  shouldBlur: isBlur.value,
                                  headers: headers,
                                );
                              },
                              errorBuilder: (context, url, error) {
                                stallTimer.value?.cancel();
                                loadState.schedule(
                                  const _PostImageLoadState.failed(),
                                );
                                return PostPlaceholderImage(
                                  post: post,
                                  shouldBlur: isBlur.value,
                                  headers: headers,
                                );
                              },
                            ),
                    ),
                  );
                },
              ),
            ),
            // Single-finger gesture overlay. Layered on top of the
            // [InteractiveViewer] using `HitTestBehavior.translucent`, the
            // overlay declares only single-pointer recognizers (tap,
            // double-tap, and conditionally vertical-drag-for-swipe). The
            // moment a second pointer arrives, the custom drag recognizer
            // resolves itself as rejected so [InteractiveViewer]'s
            // [ScaleGestureRecognizer] wins the gesture arena uncontested.
            // This is what makes pinch-to-zoom actually work; the previous
            // wrapping `GestureDetector` with standard `onVerticalDrag*`
            // consistently beat the scale recognizer to the arena.
            //
            // Tap + double-tap are mounted at all times (including while
            // zoomed) so the user can always tap to toggle the overlay or
            // double-tap to zoom back out. The swipe-up / swipe-down
            // recognizer is gated by zoom state so [InteractiveViewer]'s
            // single-finger pan is uncontested while the user is panning a
            // zoomed image.
            Positioned.fill(
              child: ValueListenableBuilder<bool>(
                valueListenable: zoomedNotifier,
                builder: (context, isZoomed, _) {
                  return _PostImageGestureOverlay(
                    onTap:
                        onTap ??
                        () {
                          ref.read(fullscreenStateProvider.notifier).toggle();
                        },
                    onDoubleTapDown: (details) {
                      tapPosition.value = details.localPosition;
                    },
                    onDoubleTap: handleDoubleTap,
                    // While zoomed, suppress swipe-up / swipe-down so the
                    // pan recognizer inside [InteractiveViewer] wins
                    // single-finger drags.
                    onSwipeUp: isZoomed ? null : onSwipeUp,
                    onSwipeDown: isZoomed ? null : onSwipeDown,
                    onVerticalDragStart: isZoomed ? null : onVerticalDragStart,
                    onVerticalDragUpdate: isZoomed
                        ? null
                        : onVerticalDragUpdate,
                    onVerticalDragEnd: isZoomed ? null : onVerticalDragEnd,
                    onVerticalDragCancel: isZoomed
                        ? null
                        : onVerticalDragCancel,
                  );
                },
              ),
            ),
            // The status chrome stays mounted while blurred: a blurred post is
            // still downloading its real image, and a load that failed has to
            // offer retry without making the user unblur the artwork first to
            // reach the button. Only the progress pill yields, because it would
            // sit on top of the unblur pill.
            Positioned(
              bottom:
                  QuickBar.preferredBottomPosition(context) +
                  (isBlur.value ? DesignTokens.controlHeightMin : 0),
              child: ValueListenableBuilder<_PostImageLoadState>(
                valueListenable: loadState,
                builder: (context, state, _) => _PostMediaStatus(
                  state: state,
                  hideProgress: isBlur.value,
                  onRetry: () => unawaited(retryLoad()),
                ),
              ),
            ),
            if (isBlur.value)
              Positioned(
                bottom: QuickBar.preferredBottomPosition(context),
                child: QuickBar.action(
                  title: Text(context.t.unsafeContent),
                  actionTitle: Text(context.t.unblur),
                  onPressed: () {
                    isBlur.value = false;
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Single-pointer gesture surface for the post viewer.
///
/// Owns a custom [SinglePointerVerticalDragRecognizer] that bows out
/// the moment a second pointer is added so [InteractiveViewer]'s
/// [ScaleGestureRecognizer] always wins multi-touch gestures. Tap and
/// double-tap remain single-pointer gestures and coexist via the
/// gesture arena as usual.
class _PostImageGestureOverlay extends StatelessWidget {
  const _PostImageGestureOverlay({
    required this.onTap,
    required this.onDoubleTapDown,
    required this.onDoubleTap,
    required this.onSwipeUp,
    required this.onSwipeDown,
    this.onVerticalDragStart,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.onVerticalDragCancel,
  });

  static const double _swipeVelocity = 250;

  final VoidCallback onTap;
  final void Function(TapDownDetails) onDoubleTapDown;
  final VoidCallback onDoubleTap;
  final VoidCallback? onSwipeUp;
  final VoidCallback? onSwipeDown;
  final VoidCallback? onVerticalDragStart;
  final ValueChanged<double>? onVerticalDragUpdate;
  final ValueChanged<double>? onVerticalDragEnd;
  final VoidCallback? onVerticalDragCancel;

  @override
  Widget build(BuildContext context) {
    final hasVerticalHandler =
        onSwipeUp != null ||
        onSwipeDown != null ||
        onVerticalDragStart != null ||
        onVerticalDragUpdate != null ||
        onVerticalDragEnd != null;

    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              TapGestureRecognizer.new,
              (instance) {
                instance.onTap = onTap;
              },
            ),
        DoubleTapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
              DoubleTapGestureRecognizer.new,
              (instance) {
                instance
                  ..onDoubleTapDown = onDoubleTapDown
                  ..onDoubleTap = onDoubleTap;
              },
            ),
        if (hasVerticalHandler)
          SinglePointerVerticalDragRecognizer:
              GestureRecognizerFactoryWithHandlers<
                SinglePointerVerticalDragRecognizer
              >(SinglePointerVerticalDragRecognizer.new, (instance) {
                instance.onStart = (_) => onVerticalDragStart?.call();
                instance.onUpdate = (details) =>
                    onVerticalDragUpdate?.call(details.delta.dy);
                instance.onEnd = (details) {
                  final velocity = details.velocity.pixelsPerSecond.dy;
                  if (onVerticalDragEnd != null) {
                    onVerticalDragEnd!(velocity);
                    return;
                  }
                  if (velocity < -_swipeVelocity) {
                    onSwipeUp?.call();
                  } else if (velocity > _swipeVelocity) {
                    onSwipeDown?.call();
                  }
                };
                instance.onCancel = onVerticalDragCancel;
              }),
      },
    );
  }
}

/// Coalesces load-state updates from image callbacks onto a single post-frame
/// commit and ignores updates after the owning widget disposes.
class _LoadStateNotifier extends ValueNotifier<_PostImageLoadState> {
  _LoadStateNotifier() : super(const _PostImageLoadState.loading(null));

  bool _disposed = false;
  _PostImageLoadState? _pending;
  bool _callbackScheduled = false;

  void setNow(_PostImageLoadState next) {
    if (_disposed) return;
    _pending = null;
    if (value != next) {
      value = next;
    }
  }

  void schedule(_PostImageLoadState next) {
    if (_disposed) return;
    final effective = _pending ?? value;
    if (effective == next) return;
    _pending = next;
    if (_callbackScheduled) return;
    _callbackScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _callbackScheduled = false;
      final target = _pending;
      _pending = null;
      if (_disposed || target == null || value == target) return;
      value = target;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _pending = null;
    super.dispose();
  }
}

@immutable
sealed class _PostImageLoadState {
  const _PostImageLoadState();

  const factory _PostImageLoadState.loading(double? progress) =
      _PostImageLoading;
  const factory _PostImageLoadState.completed() = _PostImageCompleted;
  const factory _PostImageLoadState.failed() = _PostImageFailed;
}

class _PostImageLoading extends _PostImageLoadState {
  const _PostImageLoading(this.progress);

  /// Fraction of the download completed, or `null` while the response has no
  /// known total size: an indeterminate load, not a stalled one.
  final double? progress;

  @override
  bool operator ==(Object other) =>
      other is _PostImageLoading && other.progress == progress;

  @override
  int get hashCode => Object.hash(_PostImageLoading, progress);
}

class _PostImageCompleted extends _PostImageLoadState {
  const _PostImageCompleted();

  @override
  bool operator ==(Object other) => other is _PostImageCompleted;

  @override
  int get hashCode => 0;
}

class _PostImageFailed extends _PostImageLoadState {
  const _PostImageFailed();

  @override
  bool operator ==(Object other) => other is _PostImageFailed;

  @override
  int get hashCode => 1;
}

/// Shared error/retry chrome for every media kind. The [AnimatedSwitcher]
/// cross-fades between the three load-state shapes; its child keys stay
/// stable (`completed` / `failed` / `loading`) so a percent tick does not
/// restart the transition.
class _PostMediaStatus extends StatelessWidget {
  const _PostMediaStatus({
    required this.state,
    required this.onRetry,
    this.failedTitle,
    this.hideProgress = false,
  });

  final _PostImageLoadState state;
  final VoidCallback onRetry;

  /// Title shown on the failed state. Defaults to the image copy so the
  /// image path stays byte-for-byte unchanged; video passes its own
  /// `load_video_failed` string.
  final String? failedTitle;

  /// Suppresses the progress pill. A blurred post shows its own action pill in
  /// the same slot, so only the failure — the thing the user cannot otherwise
  /// reach — is worth rendering on top of it.
  final bool hideProgress;

  @override
  Widget build(BuildContext context) {
    // The AnimatedSwitcher's child key only changes between
    // load-state TYPES (loading / completed / failed), NOT on every
    // percent tick. Previously the loading child carried a
    // ValueKey('loading-$loadPercent') which incremented per progress
    // event; the switcher then ran a 200 ms cross-fade for every
    // single percent update, producing the visible blink while a post
    // image was downloading. The pill's percent text and progress
    // value are now updated in-place inside a stable widget instead.
    return AnimatedSwitcher(
      duration: context.motionFadeDuration(AppMotion.durationMicro),
      switchInCurve: AppMotion.curveEnter,
      switchOutCurve: AppMotion.curveExit,
      transitionBuilder: (child, animation) =>
          FadeTransition(opacity: animation, child: child),
      child: switch (state) {
        _PostImageCompleted() || _PostImageLoading() when hideProgress =>
          const SizedBox.shrink(key: ValueKey('idle')),
        _PostImageCompleted() => const SizedBox.shrink(
          key: ValueKey('completed'),
        ),
        _PostImageFailed() => QuickBar.action(
          key: const ValueKey('failed'),
          title: Text(failedTitle ?? context.t.loadImageFailed),
          actionTitle: Text(context.t.retry),
          onPressed: onRetry,
        ),
        _PostImageLoading(:final progress) => _PostImageLoadingPill(
          key: const ValueKey('loading'),
          progress: progress,
        ),
      },
    );
  }
}

/// Stable loading pill whose percent text + progress value update in
/// place. Living outside [AnimatedSwitcher]'s child-key boundary so
/// the switcher does NOT cross-fade on every percent update.
class _PostImageLoadingPill extends StatelessWidget {
  const _PostImageLoadingPill({super.key, required this.progress});

  /// Fraction completed, or `null` while the response has no known total size.
  /// The pill then spins without a percentage instead of claiming 0%.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final progress = this.progress;
    // The pill used to read as a bare "47%", a number with no subject, and it
    // asked for weight 400 inline, which is what the role already carries. The
    // label now names what is loading; the visible text keeps its own role.
    //
    // With no percentage to show there is no text at all, and a ring carries
    // nothing a screen reader can say — so the label moves onto the pill.
    final pill = QuickBar.progress(
      title: progress == null
          ? null
          : Semantics(
              label: '${context.t.loadingMedia} ${(progress * 100).round()}%',
              child: Text('${(progress * 100).round()}%'),
            ),
      progress: progress,
    );

    return progress == null
        ? Semantics(label: context.t.loadingMedia, child: pill)
        : pill;
  }
}

class _PostVideo extends StatefulWidget {
  const _PostVideo({
    required this.post,
    this.onTap,
    this.onShowDetails,
    this.onSwipeUp,
    this.onSwipeDown,
    this.onVerticalDragStart,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.onVerticalDragCancel,
    this.isRouteVisible = true,
    this.isCurrentPage,
    this.chromeVisibleListenable,
  });

  final Post post;

  /// Whether the viewer's route is the one on screen.
  final bool isRouteVisible;
  final bool? isCurrentPage;
  final ValueListenable<bool>? chromeVisibleListenable;
  final VoidCallback? onTap;

  /// Wired by the post viewer to expand the details sheet. Used by both
  /// the new details icon button in the video toolbox and the swipe-up
  /// gesture (when [onSwipeUp] is null and [onShowDetails] is non-null).
  final VoidCallback? onShowDetails;

  /// Single-finger swipe-up (fast fling) handler. The post viewer wires
  /// this to expand the details sheet, mirroring the [_PostImage] gesture
  /// stack.
  final VoidCallback? onSwipeUp;

  /// Single-finger swipe-down (fast fling) handler. The post viewer
  /// wires this to dismiss the route, mirroring the [_PostImage] gesture
  /// stack.
  final VoidCallback? onSwipeDown;
  final VoidCallback? onVerticalDragStart;
  final ValueChanged<double>? onVerticalDragUpdate;
  final ValueChanged<double>? onVerticalDragEnd;
  final VoidCallback? onVerticalDragCancel;

  @override
  State<_PostVideo> createState() => _PostVideoState();
}

class _PostVideoState extends State<_PostVideo> {
  bool _visible = true;
  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: ValueKey('video_${widget.post.id}_${widget.post.serverId}'),
      onVisibilityChanged: (info) {
        if (!mounted) return;
        final visible = info.visibleFraction > 0;
        if (visible == _visible) return;
        setState(() {
          _visible = visible;
        });
      },
      child: _PostVideoContent(
        key: ValueKey(
          'video_content_${widget.post.id}_${widget.post.serverId}',
        ),
        post: widget.post,
        onTap: widget.onTap,
        onShowDetails: widget.onShowDetails,
        onSwipeUp: widget.onSwipeUp,
        onSwipeDown: widget.onSwipeDown,
        onVerticalDragStart: widget.onVerticalDragStart,
        onVerticalDragUpdate: widget.onVerticalDragUpdate,
        onVerticalDragEnd: widget.onVerticalDragEnd,
        onVerticalDragCancel: widget.onVerticalDragCancel,
        isVisible: _visible,
        isRouteVisible: widget.isRouteVisible,
        isCurrentPage: widget.isCurrentPage,
        chromeVisibleListenable: widget.chromeVisibleListenable,
      ),
    );
  }
}

class _PostVideoContent extends HookConsumerWidget {
  const _PostVideoContent({
    super.key,
    required this.post,
    required this.isVisible,
    this.isRouteVisible = true,
    this.isCurrentPage,
    this.chromeVisibleListenable,
    this.onTap,
    this.onShowDetails,
    this.onSwipeUp,
    this.onSwipeDown,
    this.onVerticalDragStart,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.onVerticalDragCancel,
  });

  final Post post;
  final bool isVisible;
  final bool isRouteVisible;
  final bool? isCurrentPage;
  final ValueListenable<bool>? chromeVisibleListenable;
  final VoidCallback? onTap;
  final VoidCallback? onShowDetails;
  final VoidCallback? onSwipeUp;
  final VoidCallback? onSwipeDown;
  final VoidCallback? onVerticalDragStart;
  final ValueChanged<double>? onVerticalDragUpdate;
  final ValueChanged<double>? onVerticalDragEnd;
  final VoidCallback? onVerticalDragCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final heroMode = context.findAncestorWidgetOfExactType<HeroMode>();
    // The lock cover is a shell sibling, not a route, so isRouteVisible stays
    // true beneath it. A video under the gate has to release its player —
    // audio and decoder both — which is what active gates, not merely pause.
    final locked = ref.watch(appLockProvider.select((it) => it.isLocked));
    final isCurrent = isCurrentPage ?? (heroMode?.enabled ?? false);
    final isActive = isCurrent && isVisible && !locked;
    final headers = ref.watch(
      postHeadersFactoryProvider(postHeadersKeyOf(post)),
    );
    final contentSettings = ref.watch(contentSettingStateProvider);
    final fullscreen = ref.watch(fullscreenStateProvider);
    final shouldBlurExplicit =
        contentSettings.blurExplicit && !contentSettings.blurTimelineOnly;
    final shouldBlur = post.rating.isExplicit && shouldBlurExplicit;
    final isBlur = useState(shouldBlur);
    final fallbackChrome = useMemoized(() => ValueNotifier<bool>(true));
    useEffect(() => fallbackChrome.dispose, [fallbackChrome]);
    final chromeVisible = useValueListenable(
      chromeVisibleListenable ?? fallbackChrome,
    );
    final markMayNeedRebuild = useMarkMayNeedRebuild();
    final isPlaying = useState(true);
    final video = useVideoPostSource(
      ref,
      post: post,
      active: isActive && !isBlur.value,
    );
    final source = video.source;
    final controller = isBlur.value ? null : source.controller;
    final seekSeconds = contentSettings.videoSeekSeconds.clamp(2, 15).toInt();
    final feedback = useState<_VideoGestureHint?>(null);
    final feedbackTimer = useRef<Timer?>(null);
    final doubleTapPosition = useRef(Offset.zero);
    // Read by the initialize continuation, which must not start playback on a
    // viewer that has since been covered.
    final routeVisibleRef = useRef(isRouteVisible);
    routeVisibleRef.value = isRouteVisible;

    useEffect(
      () => () {
        feedbackTimer.value?.cancel();
      },
      [],
    );

    void handleViewportTap() {
      if (onTap != null) {
        onTap!();
      } else {
        fallbackChrome.value = !fallbackChrome.value;
      }
    }

    void showFeedback(_VideoGestureHint hint) {
      feedback.value = hint;
      feedbackTimer.value?.cancel();
      feedbackTimer.value = Timer(const Duration(milliseconds: 650), () {
        if (context.mounted) feedback.value = null;
      });
    }

    void togglePlayback() {
      final player = controller;
      if (player == null) {
        isPlaying.value = !isPlaying.value;
        return;
      }
      isPlaying.value = !player.value.isPlaying;
      player.value.isPlaying ? player.pause() : player.play();
    }

    void seekRelative(Duration delta) {
      final player = controller;
      if (player == null || !player.value.isInitialized) return;

      final duration = player.value.duration;
      final target = player.value.position + delta;
      final clamped = target < Duration.zero
          ? Duration.zero
          : (target > duration ? duration : target);
      player.seekTo(clamped);
    }

    void handleDoubleTap() {
      if (isBlur.value) return;

      final player = controller;
      if (player == null) return;

      // The seek zones are the familiar left / centre / right thirds. A
      // double-tap on an image still belongs to the zoom gesture there; this
      // surface only ever owns video posts.
      final width = context.size?.width ?? MediaQuery.sizeOf(context).width;
      final dx = doubleTapPosition.value.dx;
      final step = Duration(seconds: seekSeconds);

      if (dx < width / 3) {
        fireHaptic(ref, AppHaptics.of(context).select);
        seekRelative(-step);
        showFeedback(
          _VideoGestureHint(Icons.fast_rewind, '-${step.inSeconds}s'),
        );
      } else if (dx > width * 2 / 3) {
        fireHaptic(ref, AppHaptics.of(context).select);
        seekRelative(step);
        showFeedback(
          _VideoGestureHint(Icons.fast_forward, '+${step.inSeconds}s'),
        );
      } else {
        fireHaptic(ref, AppHaptics.of(context).select);
        togglePlayback();
        showFeedback(
          _VideoGestureHint(isPlaying.value ? Icons.play_arrow : Icons.pause),
        );
      }
    }

    // A platform video surface keeps playing on its own when the Flutter tree
    // above it is covered, so a related timeline pushed over the viewer used
    // to keep the old video talking underneath it. Pause while the viewer is
    // not on screen, and resume only a playback the user was actually
    // watching when it got covered.
    final resumeOnShow = useRef(false);
    useEffect(() {
      final player = controller;
      if (player == null) return null;

      if (!isRouteVisible) {
        resumeOnShow.value = isPlaying.value;
        if (player.value.isPlaying) {
          unawaited(player.pause());
        }
        return null;
      }

      if (resumeOnShow.value) {
        resumeOnShow.value = false;
        if (player.value.isInitialized) {
          unawaited(player.play());
        }
      }
      return null;
    }, [isRouteVisible, controller]);

    useEffect(() {
      final player = controller;
      if (player == null) return null;

      // The effect can outlive its controller: a page change, a retry or the
      // viewer closing disposes the player while `initialize` is still
      // waiting on the platform. Every step after an await checks this flag,
      // so a dropped player is neither reported as a failure nor played into.
      var cancelled = false;
      // True until setup finishes, so the intent to autoplay is not overwritten
      // by a plugin that has not been told to play yet.
      var settingUp = true;

      // The controller's own value is the only place a failure that arrives
      // after setup shows up: `initialize` completes on the platform's
      // `initialized` event, so anything the plugin reports later cannot reach
      // the catch below. Listening for the whole life of the controller is what
      // gives the loading chrome a terminal state, keeps the play/pause
      // affordance honest when the plugin pauses on its own (backgrounding
      // does), and lets a player that answers after the timeout take its
      // failure back.
      //
      // The player also notifies ten times a second while it runs, so only the
      // facts the chrome draws from are allowed to dirty it. The playhead label
      // belongs to the plugin's own indicator, not to this page's rebuild rate.
      var sawError = player.value.hasError;
      var sawReady = player.value.isInitialized;
      var sawPlaying = player.value.isPlaying;

      void onPlayerValue() {
        if (cancelled) return;

        final value = player.value;
        final chromeChanged =
            value.hasError != sawError ||
            value.isInitialized != sawReady ||
            value.isPlaying != sawPlaying;
        sawError = value.hasError;
        sawReady = value.isInitialized;
        sawPlaying = value.isPlaying;

        if (value.hasError) {
          // An errored player is not playing, whatever the intent said. Left
          // alone, the pause glyph would keep claiming playback that stopped.
          isPlaying.value = false;
          video.reportFailure();
          return;
        }

        if (value.isInitialized) {
          video.reportReady();
          // While setting up, `isPlaying` carries the intent to autoplay; the
          // plugin has not been told to play yet, so its answer is not a fact.
          if (!settingUp) isPlaying.value = value.isPlaying;
        }

        if (chromeChanged) markMayNeedRebuild();
      }

      Future<void> initialize() async {
        // The controller is recreated only when this post becomes active
        // again, so a new visit autoplays even if the previous one was paused.
        isPlaying.value = true;

        try {
          // Nothing else bounds this wait: a platform that accepts the request
          // and stays silent would hold the toolbox open on a loader forever.
          await player.initialize().timeout(_kVideoSetupTimeout);
          if (cancelled) return;

          await player.setVolume(contentSettings.videoMuted ? 0 : 1);
          if (cancelled) return;

          // Starting here would put audio on another page if the viewer was
          // covered while the player initialized; the visibility effect above
          // resumes playback when the viewer comes back.
          if (isPlaying.value && context.mounted && routeVisibleRef.value) {
            await player.play();
            if (cancelled) return;
          }
        } catch (_) {
          // Surface the failure instead of letting it escape as an
          // unhandled async error; the viewer shows a manual retry banner.
          // A player dropped mid-setup is not a failure.
          if (!cancelled) video.reportFailure();
        } finally {
          settingUp = false;
        }
      }

      player.addListener(onPlayerValue);
      unawaited(initialize());
      return () {
        cancelled = true;
        player.removeListener(onPlayerValue);
      };
    }, [controller]);

    final hasVerticalHandler =
        onSwipeUp != null ||
        onSwipeDown != null ||
        onVerticalDragStart != null ||
        onVerticalDragUpdate != null ||
        onVerticalDragEnd != null;

    return RepaintBoundary(
      child: Stack(
        alignment: Alignment.center,
        fit: StackFit.passthrough,
        children: [
          Hero(
            key: ValueKey(post.viewId),
            tag: post.viewId,
            curve: context.motionCurve(AppMotion.curveSpringSoft),
            child: Center(
              child: AspectRatio(
                aspectRatio: post.aspectRatio,
                child: Stack(
                  fit: StackFit.passthrough,
                  children: [
                    PostPlaceholderImage(
                      post: post,
                      headers: headers,
                      shouldBlur: isBlur.value,
                    ),
                    if (controller != null) VideoPlayer(controller),
                  ],
                ),
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: handleViewportTap,
            onDoubleTapDown: (details) {
              doubleTapPosition.value = details.localPosition;
            },
            onDoubleTap: handleDoubleTap,
            child: AnimatedContainer(
              duration: context.motionFadeDuration(AppMotion.durationMicro),
              curve: AppMotion.curveEnter,
              color: chromeVisible && !isPlaying.value
                  ? AppMediaChrome.of(context).scrimSoft
                  : Colors.transparent,
              child: SafeArea(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    ChromeVisibility(
                      visible: chromeVisible && !isPlaying.value,
                      direction: ChromeHidingDirection.none,
                      scale: true,
                      glass: true,
                      enterDuration: AppMotion.durationMicro,
                      exitDuration: AppMotion.durationMicro,
                      child: _PlayPauseOverlay(
                        isPlaying: isPlaying.value,
                        onPressed: togglePlayback,
                      ),
                    ),
                    ChromeVisibility(
                      visible: chromeVisible,
                      direction: ChromeHidingDirection.toBottom,
                      glass: true,
                      child: _ToolboxOverlay(
                        isPlaying: isPlaying.value,
                        controller: controller,
                        hasError: source.hasError,
                        showProgress: !isBlur.value,
                        post: post,
                        isMuted: contentSettings.videoMuted,
                        isFullscreen: fullscreen,
                        onPlayToggle: togglePlayback,
                        onShowDetails: onShowDetails,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (hasVerticalHandler)
            Positioned.fill(
              child: _PostVideoSwipeOverlay(
                onSwipeUp: onSwipeUp,
                onSwipeDown: onSwipeDown,
                onVerticalDragStart: onVerticalDragStart,
                onVerticalDragUpdate: onVerticalDragUpdate,
                onVerticalDragEnd: onVerticalDragEnd,
                onVerticalDragCancel: onVerticalDragCancel,
              ),
            ),
          // Double-tap feedback: a brief, non-interactive echo of the action
          // so a seek is visible even when the toolbox is hidden.
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: AnimatedSwitcher(
                  duration: context.motionFadeDuration(AppMotion.durationMicro),
                  switchInCurve: AppMotion.curveEnter,
                  switchOutCurve: AppMotion.curveExit,
                  transitionBuilder: (child, animation) {
                    if (context.reducedMotion) {
                      return FadeTransition(opacity: animation, child: child);
                    }
                    return FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.90,
                          end: 1.0,
                        ).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: feedback.value == null
                      ? const SizedBox.shrink(
                          key: ValueKey('video_feedback_hidden'),
                        )
                      : _VideoGestureFeedback(
                          key: ValueKey(
                            'video_feedback_${feedback.value!.icon.codePoint}'
                            '_${feedback.value!.label}',
                          ),
                          hint: feedback.value!,
                        ),
                ),
              ),
            ),
          ),
          if (isBlur.value)
            Positioned(
              bottom: QuickBar.preferredBottomPosition(context) + 24,
              child: QuickBar.action(
                title: Text(context.t.unsafeContent),
                actionTitle: Text(context.t.unblur),
                onPressed: () {
                  isBlur.value = false;
                },
              ),
            ),
          // Playback failure chrome, offset like the blur notice so both
          // sit clear of the bottom toolbox.
          if (!isBlur.value && source.hasError)
            Positioned(
              bottom: QuickBar.preferredBottomPosition(context) + 24,
              child: _PostMediaStatus(
                state: const _PostImageFailed(),
                failedTitle: context.t.loadVideoFailed,
                onRetry: () => unawaited(video.retry()),
              ),
            ),
        ],
      ),
    );
  }
}

class _ToolboxOverlay extends ConsumerWidget {
  const _ToolboxOverlay({
    required this.post,
    required this.controller,
    required this.hasError,
    required this.showProgress,
    required this.isPlaying,
    required this.isMuted,
    required this.isFullscreen,
    this.onPlayToggle,
    this.onShowDetails,
  });

  final bool isPlaying;

  /// The player this overlay may talk to: null while the post is blurred or the
  /// source has not produced a controller yet.
  final VideoPlayerController? controller;

  /// Playback is known to be dead, so the progress row is replaced by the
  /// viewer's retry banner.
  final bool hasError;

  /// Whether there is a load to report. False for a blurred post, whose player
  /// is withheld on purpose: an indeterminate bar there would claim a load that
  /// can never finish.
  final bool showProgress;

  final Post post;
  final bool isMuted;
  final bool isFullscreen;
  final VoidCallback? onPlayToggle;
  final VoidCallback? onShowDetails;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewPadding = context.mqViewPadding;
    final chrome = AppMediaChrome.of(context);
    const pill = BorderRadius.all(Radius.circular(DesignTokens.radiusFull));
    final onPlayToggle = this.onPlayToggle;

    // Two capsules of the viewer's glass: the post's own actions at the
    // trailing edge, where the image viewer keeps them, and the player's
    // transport along the bottom. The glass carries the contrast, so the
    // frame between them is left uncovered rather than darkened.
    return GlassBackdropGroup(
      child: Padding(
        padding: EdgeInsets.only(
          left: viewPadding.left + DesignTokens.spacingSm,
          right: viewPadding.right + DesignTokens.spacingSm,
          bottom: viewPadding.bottom + DesignTokens.spacingSm,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            MediaGlass(
              borderRadius: pill,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onShowDetails != null)
                    PostDetailsButton(onPressed: onShowDetails!),
                  PostFavoriteButton(
                    key: ValueKey('fav_${post.id}_${post.serverId}'),
                    post: post,
                  ),
                  PostDownloadButton(
                    key: ValueKey('dl_${post.id}_${post.serverId}'),
                    post: post,
                  ),
                ],
              ),
            ),
            const SizedBox(height: DesignTokens.spacingSm),
            MediaGlass(
              borderRadius: pill,
              child: Row(
                children: [
                  if (onPlayToggle != null)
                    IconButton(
                      padding: const EdgeInsets.all(DesignTokens.spacingMd),
                      color: chrome.foreground,
                      tooltip: isPlaying
                          ? context.t.viewer.pause
                          : context.t.viewer.play,
                      onPressed: onPlayToggle,
                      icon: Icon(
                        isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                  Expanded(
                    child: showProgress && !hasError
                        ? _Progress(controller: controller)
                        : const SizedBox.shrink(),
                  ),
                  IconButton(
                    padding: const EdgeInsets.all(DesignTokens.spacingMd),
                    color: chrome.foreground,
                    tooltip: isMuted
                        ? context.t.viewer.unmute
                        : context.t.viewer.mute,
                    onPressed: () async {
                      final mute = await ref
                          .read(contentSettingStateProvider.notifier)
                          .toggleVideoPlayerMute();
                      await controller?.setVolume(mute ? 0 : 1);
                    },
                    icon: Icon(
                      isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                    ),
                  ),
                  IconButton(
                    padding: const EdgeInsets.all(DesignTokens.spacingMd),
                    color: chrome.foreground,
                    tooltip: isFullscreen
                        ? context.t.viewer.exitFullscreen
                        : context.t.viewer.fullscreen,
                    icon: Icon(
                      isFullscreen
                          ? Icons.fullscreen_exit_rounded
                          : Icons.fullscreen_rounded,
                    ),
                    onPressed: () {
                      ref
                          .read(fullscreenStateProvider.notifier)
                          .toggle(shouldLandscape: post.width > post.height);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Velocity-based swipe-up / swipe-down recognizer for the post viewer's
/// video player. Mirrors the [_PostImage] gesture stack: rejects on
/// multi-touch (so future pinch-to-zoom on video would win uncontested),
/// fires only on fast vertical flings (threshold 500 px/s).
class _PostVideoSwipeOverlay extends StatelessWidget {
  const _PostVideoSwipeOverlay({
    required this.onSwipeUp,
    required this.onSwipeDown,
    this.onVerticalDragStart,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.onVerticalDragCancel,
  });

  static const double _swipeVelocity = 250;

  final VoidCallback? onSwipeUp;
  final VoidCallback? onSwipeDown;
  final VoidCallback? onVerticalDragStart;
  final ValueChanged<double>? onVerticalDragUpdate;
  final ValueChanged<double>? onVerticalDragEnd;
  final VoidCallback? onVerticalDragCancel;

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        SinglePointerVerticalDragRecognizer:
            GestureRecognizerFactoryWithHandlers<
              SinglePointerVerticalDragRecognizer
            >(SinglePointerVerticalDragRecognizer.new, (instance) {
              instance.onStart = (_) => onVerticalDragStart?.call();
              instance.onUpdate = (details) =>
                  onVerticalDragUpdate?.call(details.delta.dy);
              instance.onEnd = (details) {
                final velocity = details.velocity.pixelsPerSecond.dy;
                if (onVerticalDragEnd != null) {
                  onVerticalDragEnd!(velocity);
                  return;
                }
                if (velocity < -_swipeVelocity) {
                  onSwipeUp?.call();
                } else if (velocity > _swipeVelocity) {
                  onSwipeDown?.call();
                }
              };
              instance.onCancel = onVerticalDragCancel;
            }),
      },
    );
  }
}

@immutable
class _VideoGestureHint {
  const _VideoGestureHint(this.icon, [this.label]);

  final IconData icon;

  /// Null for the play/pause echo, which reads better as an icon alone.
  final String? label;
}

class _VideoGestureFeedback extends StatelessWidget {
  const _VideoGestureFeedback({super.key, required this.hint});

  final _VideoGestureHint hint;

  @override
  Widget build(BuildContext context) {
    final label = hint.label;
    final chrome = AppMediaChrome.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: chrome.scrim,
        borderRadius: BorderRadius.circular(DesignTokens.radiusXl),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.spacingLg,
          vertical: DesignTokens.spacingSm,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hint.icon,
              color: chrome.foreground,
              size: DesignTokens.iconAction,
            ),
            if (label != null) ...[
              const SizedBox(width: DesignTokens.spacingSm),
              Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(color: chrome.foreground),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlayPauseOverlay extends StatelessWidget {
  const _PlayPauseOverlay({required this.isPlaying, required this.onPressed});

  final bool isPlaying;
  final void Function()? onPressed;

  @override
  Widget build(BuildContext context) {
    final chrome = AppMediaChrome.of(context);
    // The large target a thumb finds over a paused frame. A screen reader
    // meets the transport's own play control instead, which is always there,
    // so this one is not announced a second time.
    return ExcludeSemantics(
      child: MediaGlass(
        borderRadius: const BorderRadius.all(
          Radius.circular(DesignTokens.radiusFull),
        ),
        child: IconButton(
          padding: const EdgeInsets.all(DesignTokens.spacingLg),
          color: chrome.foreground,
          iconSize: DesignTokens.brandMarkSize,
          icon: Icon(
            isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          ),
          onPressed: onPressed,
        ),
      ),
    );
  }
}

/// The transport's middle: the playhead clock, the scrub track and the
/// length, or a load bar while the player has nothing to report yet.
class _Progress extends StatelessWidget {
  const _Progress({required this.controller});

  /// The player to read progress from, or null while the source has not
  /// produced one yet. Both cases are drawn as a load in progress.
  final VideoPlayerController? controller;

  @override
  Widget build(BuildContext context) {
    final controller = this.controller;
    final chrome = AppMediaChrome.of(context);

    if (controller == null || !controller.value.isInitialized) {
      // The bar is the only thing saying anything is happening, and a bar
      // with no label says nothing to a screen reader at all.
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: DesignTokens.spacingSm),
        child: Semantics(
          label: context.t.loadingMedia,
          child: ClipRRect(
            borderRadius: const BorderRadius.all(
              Radius.circular(DesignTokens.radiusFull),
            ),
            child: LinearProgressIndicator(
              minHeight: _Scrubber.trackHeight,
              valueColor: AlwaysStoppedAnimation<Color>(chrome.foreground),
              backgroundColor: chrome.track,
            ),
          ),
        ),
      );
    }

    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) => _Scrubber(
        key: ObjectKey(controller),
        controller: controller,
        value: value,
      ),
    );
  }
}

class _Scrubber extends HookWidget {
  const _Scrubber({super.key, required this.controller, required this.value});

  /// The resting thickness of the track; it thickens while it is held.
  static const trackHeight = 4.0;

  /// How far a screen-reader adjust step moves the playhead.
  static const _seekStep = Duration(seconds: 5);

  final VideoPlayerController controller;
  final VideoPlayerValue value;

  @override
  Widget build(BuildContext context) {
    final chrome = AppMediaChrome.of(context);
    final scheme = context.colorScheme;
    // The fraction under the finger while the track is held: the playhead and
    // the clock follow the finger rather than the player's last report.
    final held = useState<double?>(null);
    final resume = useRef(false);
    final gesture = useRef(0);
    final target = useRef<Duration?>(null);
    final pending = useRef<Future<void>?>(null);

    final duration = value.duration;
    final total = duration.inMilliseconds;
    final played = total <= 0
        ? 0.0
        : (value.position.inMilliseconds / total).clamp(0.0, 1.0);
    final loaded = total <= 0
        ? 0.0
        : (value.buffered.fold<int>(
                    0,
                    (end, range) => max(end, range.end.inMilliseconds),
                  ) /
                  total)
              .clamp(0.0, 1.0);
    final fraction = held.value ?? played;
    final position = held.value == null ? value.position : duration * fraction;

    String clock(Duration time) {
      final seconds = time.inSeconds.remainder(60).toString().padLeft(2, '0');
      return '${time.inMinutes}:$seconds';
    }

    Duration clamp(Duration time) {
      if (time < Duration.zero) return Duration.zero;
      if (time > duration) return duration;
      return time;
    }

    // One platform seek at a time. While it runs, keep only the latest
    // requested position and let the thumb follow the finger independently.
    Future<void> drain() async {
      try {
        while (context.mounted && target.value != null) {
          final position = target.value!;
          target.value = null;
          if (position != controller.value.position) {
            await controller.seekTo(position);
          }
        }
      } finally {
        pending.value = null;
      }
    }

    Future<void> seek(Duration time) {
      if (duration <= Duration.zero) return Future.value();
      target.value = clamp(time);
      return pending.value ??= Future<void>.microtask(drain);
    }

    Future<void> release({required bool commit}) async {
      final at = held.value;
      if (at == null) return;
      final id = gesture.value;
      await (commit ? seek(duration * at) : pending.value);
      if (!context.mounted || id != gesture.value) return;
      held.value = null;
      final shouldResume = resume.value;
      resume.value = false;
      if (shouldResume &&
          controller.value.isInitialized &&
          !controller.value.hasError &&
          ModalRoute.of(context)?.isCurrent != false) {
        await controller.play();
      }
    }

    final clockStyle = context.theme.textTheme.labelSmall?.copyWith(
      color: chrome.foreground,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    // The track is a thin drag target. A slider node gives TalkBack and
    // switch access a way to read the playhead and move it without aiming at
    // it; the clocks either side say the same to a sighted reader.
    return Row(
      children: [
        ExcludeSemantics(child: Text(clock(position), style: clockStyle)),
        Expanded(
          child: Semantics(
            slider: true,
            label: context.t.videoPosition,
            value: '${clock(position)} / ${clock(duration)}',
            increasedValue: clock(clamp(position + _seekStep)),
            decreasedValue: clock(clamp(position - _seekStep)),
            onIncrease: total > 0 ? () => seek(position + _seekStep) : null,
            onDecrease: total > 0 ? () => seek(position - _seekStep) : null,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                double at(Offset local) =>
                    _ScrubberPainter.fractionAt(local.dx, width);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) =>
                      seek(duration * at(details.localPosition)),
                  onHorizontalDragStart: (details) {
                    // The player holds still under the finger and picks up
                    // again where it is let go.
                    gesture.value++;
                    resume.value = resume.value || value.isPlaying;
                    if (value.isPlaying) unawaited(controller.pause());
                    held.value = at(details.localPosition);
                  },
                  onHorizontalDragUpdate: (details) {
                    held.value = at(details.localPosition);
                    unawaited(seek(duration * held.value!));
                  },
                  onHorizontalDragEnd: (_) => release(commit: true),
                  onHorizontalDragCancel: () => release(commit: false),
                  // The full height of the capsule is the target, at the 48 dp
                  // floor, so a scrub need not land on the hairline itself.
                  child: SizedBox(
                    height: DesignTokens.controlHeightMin,
                    child: CustomPaint(
                      painter: _ScrubberPainter(
                        played: fraction,
                        loaded: loaded,
                        held: held.value != null,
                        track: chrome.track,
                        loadedColor: chrome.foregroundMuted,
                        playedColor: scheme.primary,
                        thumb: chrome.foreground,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        ExcludeSemantics(child: Text(clock(duration), style: clockStyle)),
      ],
    );
  }
}

/// A rounded track in three lengths (the whole video, what is loaded, what
/// has played) and a round thumb at the playhead. The track is inset by the
/// thumb's radius, so the thumb never runs past either end.
class _ScrubberPainter extends CustomPainter {
  const _ScrubberPainter({
    required this.played,
    required this.loaded,
    required this.held,
    required this.track,
    required this.loadedColor,
    required this.playedColor,
    required this.thumb,
  });

  static const _inset = DesignTokens.spacingMd;

  /// The playhead fraction for a point [dx] along a track [width] wide.
  static double fractionAt(double dx, double width) {
    final span = width - _inset * 2;
    if (span <= 0) return 0;
    return ((dx - _inset) / span).clamp(0.0, 1.0);
  }

  final double played;
  final double loaded;
  final bool held;
  final Color track;
  final Color loadedColor;
  final Color playedColor;
  final Color thumb;

  @override
  void paint(Canvas canvas, Size size) {
    final height = held ? _Scrubber.trackHeight * 1.5 : _Scrubber.trackHeight;
    final span = size.width - _inset * 2;
    if (span <= 0) return;
    final top = (size.height - height) / 2;
    final radius = Radius.circular(height / 2);

    void bar(double fraction, Color color) {
      if (fraction <= 0) return;
      canvas.drawRRect(
        RRect.fromLTRBR(
          _inset,
          top,
          _inset + span * fraction,
          top + height,
          radius,
        ),
        Paint()..color = color,
      );
    }

    bar(1, track);
    bar(loaded, loadedColor);
    bar(played, playedColor);
    canvas.drawCircle(
      Offset(_inset + span * played, size.height / 2),
      held ? 8 : 6,
      Paint()..color = thumb,
    );
  }

  @override
  bool shouldRepaint(_ScrubberPainter old) =>
      old.played != played ||
      old.loaded != loaded ||
      old.held != held ||
      old.track != track ||
      old.loadedColor != loadedColor ||
      old.playedColor != playedColor ||
      old.thumb != thumb;
}

class _PostUnknown extends ConsumerWidget {
  const _PostUnknown({
    required this.post,
    this.onSwipeUp,
    this.onSwipeDown,
    this.onVerticalDragStart,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.onVerticalDragCancel,
  });

  final Post post;
  final VoidCallback? onSwipeUp;
  final VoidCallback? onSwipeDown;
  final VoidCallback? onVerticalDragStart;
  final ValueChanged<double>? onVerticalDragUpdate;
  final ValueChanged<double>? onVerticalDragEnd;
  final VoidCallback? onVerticalDragCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final headers = ref.watch(
      postHeadersFactoryProvider(postHeadersKeyOf(post)),
    );
    final contentSettings = ref.watch(contentSettingStateProvider);
    final shouldBlurExplicit =
        contentSettings.blurExplicit && !contentSettings.blurTimelineOnly;
    final hasVerticalHandler =
        onSwipeUp != null ||
        onSwipeDown != null ||
        onVerticalDragStart != null ||
        onVerticalDragUpdate != null ||
        onVerticalDragEnd != null;

    return Stack(
      alignment: Alignment.center,
      fit: StackFit.passthrough,
      children: [
        Hero(
          tag: post.viewId,
          curve: context.motionCurve(AppMotion.curveSpringSoft),
          child: PostPlaceholderImage(
            post: post,
            shouldBlur: shouldBlurExplicit && post.rating.isExplicit,
            headers: headers,
          ),
        ),
        if (hasVerticalHandler)
          Positioned.fill(
            child: _PostVideoSwipeOverlay(
              onSwipeUp: onSwipeUp,
              onSwipeDown: onSwipeDown,
              onVerticalDragStart: onVerticalDragStart,
              onVerticalDragUpdate: onVerticalDragUpdate,
              onVerticalDragEnd: onVerticalDragEnd,
              onVerticalDragCancel: onVerticalDragCancel,
            ),
          ),
        Positioned(
          bottom:
              context.mediaQuery.viewInsets.bottom +
              kBottomNavigationBarHeight +
              32,
          // The guard decides whether the action exists at all: an address the
          // app will not open used to leave a button that swallowed the tap.
          child: isSafeUrl(post.originalFile)
              ? QuickBar.action(
                  title: Text(
                    context.t.unsupportedMedia(
                      fileExt: post.content.url.fileExt,
                    ),
                  ),
                  actionTitle: Text(context.t.openExternally),
                  onPressed: () => launchUrlString(
                    post.originalFile,
                    mode: LaunchMode.externalApplication,
                  ),
                )
              : QuickBar(
                  title: Text(
                    context.t.unsupportedMedia(
                      fileExt: post.content.url.fileExt,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
