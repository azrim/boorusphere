import 'dart:async';
import 'dart:io';

import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/utils/extensions/string.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:video_player/video_player.dart';

class VideoPostSource {
  VideoPostSource({this.controller, this.hasError = false});

  final VideoPlayerController? controller;

  /// True once playback is known not to be running: the player could not be
  /// created, `initialize` threw or timed out, or the player itself reported an
  /// error through its value — which is the only way a failure that arrives
  /// after setup can be heard at all. The viewer shows a manual retry banner
  /// while set, and [reportReady] clears it if the player recovers.
  final bool hasError;

  VideoPostSource copyWith({
    VideoPlayerController? controller,
    bool? hasError,
  }) {
    return VideoPostSource(
      controller: controller ?? this.controller,
      hasError: hasError ?? this.hasError,
    );
  }

  @override
  bool operator ==(covariant VideoPostSource other) {
    if (identical(this, other)) return true;

    return other.controller == controller && other.hasError == hasError;
  }

  @override
  int get hashCode => Object.hash(controller, hasError);
}

/// Handle returned by [useVideoPostSource]: the current [VideoPostSource]
/// plus the failure-path callbacks the viewer wires into its chrome.
typedef VideoPostHandle = ({
  VideoPostSource source,
  void Function() reportFailure,
  void Function() reportReady,
  Future<void> Function() retry,
});

VideoPostHandle useVideoPostSource(
  WidgetRef ref, {
  required Post post,
  required bool active,
}) {
  return use(_VideoPostHook(ref, post: post, active: active));
}

class _VideoPostHook extends Hook<VideoPostHandle> {
  const _VideoPostHook(this.ref, {required this.post, required this.active});

  final WidgetRef ref;
  final Post post;
  final bool active;

  @override
  _VideoPostState createState() => _VideoPostState();
}

class _VideoPostState extends HookState<VideoPostHandle, _VideoPostHook> {
  VideoPostSource source = VideoPostSource();

  /// Bumped whenever a setup starts or is dropped. A continuation compares
  /// the value it captured before its last await, so a page change, a retry
  /// or a disposal invalidates the setups it interrupts: a slow lookup can
  /// no longer publish a controller over a newer one (leaking the player it
  /// replaced) or after the widget is gone.
  int _generation = 0;

  /// A short swipe or a player still buffering should consume only its stream.
  void Function()? _stopCache;
  static const _stablePlayback = Duration(seconds: 2);

  /// Flags the source as failed so the viewer shows its retry banner.
  ///
  /// Idempotent: the player keeps reporting the same error on every later
  /// notification, and a failure that is already showing needs no rebuild.
  void reportFailure() {
    if (source.hasError || !context.mounted) return;

    setState(() {
      source = source.copyWith(hasError: true);
    });
  }

  /// Clears a failure the player has since outgrown.
  ///
  /// Setup can answer after the viewer has already given up on it — the
  /// initialization is bounded by a timeout — and a retry banner left over a
  /// player that turns out to work is worse than the loader it replaced.
  void reportReady() {
    if (!source.hasError || !context.mounted) return;

    setState(() {
      source = source.copyWith(hasError: false);
    });
  }

  /// Streams the media straight from the server so playback can start before
  /// the whole file arrives, unless the video was watched before, in which
  /// case it replays from the disk cache without a request.
  ///
  /// Servers that hotlink-protect their CDN (Gelbooru among them) only accept
  /// the request with the same Referer/User-Agent headers the image requests
  /// already use. The background cache download sends the same ones, so the
  /// stored file is the response playback would have received.
  Future<void> createController() async {
    if (!hook.active) return;

    final generation = ++_generation;
    final mediaUrl = hook.post.content.url;
    final cache = hook.ref.read(mediaCacheProvider);

    File? cached;
    try {
      // A cache lookup is a small index read, but playback must not wait on
      // storage or a platform channel that never answers: after this the
      // network path is taken and the video still plays.
      cached = await cache.lookup(mediaUrl).timeout(const Duration(seconds: 2));
    } catch (e, stack) {
      mainLog.w('VideoPost: failed to read the cache for $mediaUrl', e, stack);
    }
    if (!_stillCurrent(mediaUrl, generation)) return;

    if (cached != null) {
      final controller = VideoPlayerController.file(
        cached,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      unawaited(controller.setLooping(true));
      setState(() {
        source = source.copyWith(controller: controller);
      });
      return;
    }

    final Map<String, String> headers;
    try {
      final cookieJar = hook.ref.read(cookieJarProvider);
      final cookies = await cookieJar.loadForRequest(mediaUrl.toUri());
      if (!_stillCurrent(mediaUrl, generation)) return;
      headers = hook.ref.read(
        postHeadersFactoryProvider(
          postHeadersKeyOf(hook.post),
          cookies: cookies,
        ),
      );
    } catch (e, stack) {
      // The request cannot be prepared even though the player is fine; an
      // unreadable cookie store, a header factory that throws. Fail the same
      // way as a broken player: an escaping error would leave the viewer on
      // a loader with no retry banner. A setup dropped while awaiting is not
      // a failure.
      if (!_stillCurrent(mediaUrl, generation)) return;
      mainLog.w(
        'VideoPost: failed to prepare the request for $mediaUrl',
        e,
        stack,
      );
      reportFailure();
      return;
    }

    final controller = VideoPlayerController.networkUrl(
      mediaUrl.toUri(),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      httpHeaders: headers,
    );
    unawaited(controller.setLooping(true));

    setState(() {
      source = source.copyWith(controller: controller);
    });

    Timer? delay;
    var downloading = false;
    void watchPlayback() {
      final value = controller.value;
      if (!value.isInitialized ||
          !value.isPlaying ||
          value.isBuffering ||
          value.hasError) {
        delay?.cancel();
        delay = null;
        return;
      }
      delay ??= Timer(_stablePlayback, () async {
        if (!_stillCurrent(mediaUrl, generation)) return;
        controller.removeListener(watchPlayback);
        downloading = true;
        try {
          await cache.cache(mediaUrl, headers);
        } catch (error, stack) {
          mainLog.w('VideoPost: background cache failed', error, stack);
        } finally {
          downloading = false;
        }
      });
    }

    controller.addListener(watchPlayback);
    _stopCache = () {
      delay?.cancel();
      controller.removeListener(watchPlayback);
      if (downloading) cache.cancel(mediaUrl);
    };
  }

  /// Whether this setup still owns the slot: [mediaUrl] still belongs to the
  /// post this hook shows, no newer setup or teardown has replaced it, and
  /// the widget is still able to take a controller.
  bool _stillCurrent(String mediaUrl, int generation) =>
      generation == _generation &&
      hook.active &&
      hook.post.content.url == mediaUrl &&
      context.mounted;

  /// Manual retry: drop the failed controller and request the media again. The
  /// fresh controller instance re-triggers the viewer's
  /// `useEffect([controller])`, so no extra nonce is required.
  Future<void> retry() async {
    destroyController();
    final generation = _generation;
    final mediaUrl = hook.post.content.url;

    // The copy on disk is the one that failed to play, so a retry has to
    // fetch the video again instead of being handed the same bytes back.
    try {
      await hook.ref.read(mediaCacheProvider).remove(mediaUrl);
    } catch (e, stack) {
      mainLog.w(
        'VideoPost: failed to drop the cached video for $mediaUrl',
        e,
        stack,
      );
    }
    // A page change or a disposal during the removal owns the slot now.
    if (generation != _generation || !context.mounted) return;

    // Force a rebuild so the disposed controller is dropped from the tree
    // before the replacement is created.
    setState(() {});
    await createController();
  }

  void destroyController() {
    _generation++;
    _stopCache?.call();
    _stopCache = null;
    unawaited(source.controller?.pause());
    source.controller?.dispose();
    source = VideoPostSource();
  }

  @override
  void initHook() {
    super.initHook();
    createController();
  }

  @override
  void didUpdateHook(_VideoPostHook oldHook) {
    super.didUpdateHook(oldHook);
    if (oldHook.active != hook.active ||
        oldHook.post.id != hook.post.id ||
        oldHook.post.content.url != hook.post.content.url) {
      destroyController();
      createController();
    }
  }

  @override
  VideoPostHandle build(BuildContext context) => (
    source: source,
    reportFailure: reportFailure,
    reportReady: reportReady,
    retry: retry,
  );

  @override
  void dispose() {
    destroyController();
    super.dispose();
  }

  @override
  String get debugLabel => 'useVideoPost';
}
