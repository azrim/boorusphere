import 'dart:async';
import 'dart:io';

import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_entry.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_progress.dart';
import 'package:boorusphere/data/repository/downloads/user_download_repo.dart';
import 'package:boorusphere/data/repository/favorite_post/user_favorite_post_repo.dart';
import 'package:boorusphere/data/repository/media_cache/media_cache.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/data/repository/web_clearance/web_clearance_repo.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/env_repo.dart';
import 'package:boorusphere/domain/repository/version_repo.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/app_lock/app_lock_state.dart';
import 'package:boorusphere/presentation/provider/app_lock/entity/app_lock_data.dart';
import 'package:boorusphere/presentation/provider/fullscreen_state.dart';
import 'package:boorusphere/presentation/provider/settings/content_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/entity/content_setting.dart';
import 'package:boorusphere/presentation/routes/route_visibility.dart';
import 'package:boorusphere/presentation/screens/post/enhanced_post_viewer.dart';
import 'package:boorusphere/presentation/screens/post/post_media.dart';
import 'package:boorusphere/presentation/screens/post/post_placeholder_image.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/gestures/swipe_mode.dart';
import 'package:boorusphere/presentation/widgets/media_glass.dart';
import 'package:boorusphere/presentation/widgets/motion/chrome_visibility.dart';
// The cache manager exposes its own `DownloadProgress`; this test wants the
// downloads entity of the same name.
import 'package:cached_network_image_ce/cached_network_image.dart'
    hide DownloadProgress;
import 'package:dio/dio.dart';
// `LocalFileSystem` avoids `File.runtimeType == File`, which memory-maps files
// on Windows via `ImmutableBuffer.fromFilePath` and blocks temp cleanup.
// ignore: depend_on_referenced_packages
import 'package:file/local.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mocktail/mocktail.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:visibility_detector/visibility_detector.dart';
// ignore: depend_on_referenced_packages
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

import '../../../utils/hive.dart';
import '../../../utils/video_player.dart';

class _NonLinearAndroidTextScaler extends TextScaler {
  const _NonLinearAndroidTextScaler();

  @override
  double get textScaleFactor => 2.0;

  @override
  double scale(double fontSize) {
    if (fontSize >= 30) return fontSize;
    if (fontSize >= 20) return fontSize * 1.45;
    return fontSize * 2.0;
  }

  @override
  bool operator ==(Object other) => other is _NonLinearAndroidTextScaler;

  @override
  int get hashCode => runtimeType.hashCode;
}

class _FakeAppLock extends AppLock {
  @override
  AppLockData build() => const AppLockData(enabled: true, hasPin: true);

  void setLocked(bool value) => state = state.copyWith(locked: value);
}

class _FakeContentSettings extends ContentSettingState {
  _FakeContentSettings([
    this._setting = const ContentSetting(volumeKeyNavigation: true),
  ]);

  final ContentSetting _setting;

  @override
  ContentSetting build() => _setting;
}

class _FakeWakelock extends WakelockPlusPlatformInterface {
  final changes = <bool>[];

  @override
  Future<void> toggle({required bool enable}) async => changes.add(enable);
}

class _MockImageCache extends Mock implements DefaultCacheManager {}

class MockEnvRepo extends Mock implements EnvRepo {}

class MockVersionRepo extends Mock implements VersionRepo {}

/// The viewer asks the disk cache before it builds a controller, and the path
/// provider plugin has no answer in widget tests. This stub keeps the surface
/// on the network path the retry banner covers.
class _StubMediaCache extends MediaCache {
  _StubMediaCache({this.hit})
    : super(
        client: Dio(),
        directory: () async => throw UnsupportedError('no directory'),
      );

  File? hit;
  final cacheCalls = <String>[];
  final _stored = StreamController<String>.broadcast();

  @override
  Stream<String> get onStored => _stored.stream;

  void emitStored(String url) => _stored.add(url);

  @override
  Future<File?> lookup(String url) async => hit;

  @override
  Future<File?> cache(String url, Map<String, String> headers) async {
    cacheCalls.add(url);
    return null;
  }

  @override
  void dispose() {
    unawaited(_stored.close());
    super.dispose();
  }
}

/// The real [FullscreenState] reads `envRepoProvider` from its own dispose
/// hook, which throws once the test's container is torn down. The video
/// surface only needs the boolean, so skip the hook here.
class _FakeFullscreenState extends FullscreenState {
  @override
  bool build() => false;
}

class _SeekingPlatform extends FakeVideoPlayerPlatform {
  final positions = <Duration>[];
  final gates = <Completer<void>>[];

  @override
  Future<void> seekTo(int playerId, Duration position) {
    positions.add(position);
    final gate = Completer<void>();
    gates.add(gate);
    return gate.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HiveTestContainer hiveContainer;
  late MockEnvRepo envRepo;
  late MockVersionRepo versionRepo;
  late _MockImageCache imageCache;

  Post makePost({
    required int id,
    required String original,
    required String sample,
    String? preview,
  }) {
    return Post(
      id: id,
      serverId: 'test',
      originalFile: original,
      sampleFile: sample,
      previewFile: preview ?? sample,
      // `g` resolves to questionable — never explicit, so nothing blurs.
      rateValue: 'g',
      width: 100,
      height: 100,
    );
  }

  final imagePost = makePost(
    id: 1,
    original: 'https://example.com/original.jpg',
    sample: 'https://example.com/sample.jpg',
    preview: 'https://example.com/preview.jpg',
  );
  final unknownPost = makePost(
    id: 2,
    original: 'https://example.com/original.zip',
    sample: 'https://example.com/sample.zip',
    preview: 'https://example.com/preview.zip',
  );
  final videoPost = makePost(
    id: 3,
    original: 'https://example.com/original.mp4',
    sample: 'https://example.com/sample.jpg',
    preview: 'https://example.com/preview.jpg',
  );

  setUpAll(() async {
    hiveContainer = HiveTestContainer();
    // Toolbox (favorite + download buttons) reads these three boxes; the
    // downloads boxes are opened directly to skip `UserDownloadsRepo.prepare`
    // (which would call `FlutterDownloader.initialize`).
    await UserSettingsRepo.prepare();
    await UserFavoritePostRepo.prepare();
    await Hive.openBox<DownloadEntry>(UserDownloadsRepo.entryKey);
    await Hive.openBox<DownloadProgress>(UserDownloadsRepo.progressKey);
  });

  tearDownAll(() async {
    await hiveContainer.dispose();
  });

  setUp(() {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    // The default 500 ms update interval arms a repeating Timer that would
    // outlive the test; deferring to a post-frame callback instead keeps the
    // fake clock clean.
    VisibilityDetectorController.instance.updateInterval = Duration.zero;

    imageCache = _MockImageCache();
    when(
      () => imageCache.getImageFile(
        any(),
        key: any(named: 'key'),
        headers: any(named: 'headers'),
        withProgress: any(named: 'withProgress'),
        maxHeight: any(named: 'maxHeight'),
        maxWidth: any(named: 'maxWidth'),
      ),
    ).thenAnswer((_) => const Stream.empty());
    when(() => imageCache.removeFile(any())).thenAnswer((_) async {});
    // Assign without reading the lazy default: constructing it starts disk
    // and path-provider work. Each test in this isolate installs a fresh fake.
    CachedNetworkImageProvider.defaultCacheManager = imageCache;

    envRepo = MockEnvRepo();
    versionRepo = MockVersionRepo();

    when(() => envRepo.sdkVersion).thenReturn(33);
    when(() => envRepo.appVersion).thenReturn(AppVersion.zero);
    when(() => versionRepo.current).thenReturn(AppVersion.zero);
  });

  tearDown(() {
    VisibilityDetectorController.instance.updateInterval = const Duration(
      milliseconds: 500,
    );
  });

  Widget harness(
    Post post, {
    ValueChanged<bool>? onZoomChanged,
    Listenable? zoomResetSignal,
    bool viewer = false,
    List<Post>? viewerPosts,
    SwipeMode swipeMode = SwipeMode.horizontal,
    bool reducedMotion = false,
    List<NavigatorObserver> navigatorObservers = const [],
    MediaCache? mediaCache,
    ContentSetting? contentSetting,
    WebClearanceRepo? clearanceRepo,
  }) {
    final body = viewer
        ? EnhancedPostViewer(
            initial: 0,
            posts: viewerPosts ?? [post, unknownPost],
            swipeMode: swipeMode,
          )
        : PostMedia(
            post: post,
            onZoomChanged: onZoomChanged,
            zoomResetSignal: zoomResetSignal,
          );
    return ProviderScope(
      overrides: [
        appLockProvider.overrideWith(_FakeAppLock.new),
        settingsRepoProvider.overrideWithValue(UserSettingsRepo(null)),
        contentSettingStateProvider.overrideWith(
          () => _FakeContentSettings(
            contentSetting ?? const ContentSetting(volumeKeyNavigation: true),
          ),
        ),
        envRepoProvider.overrideWithValue(envRepo),
        versionRepoProvider.overrideWithValue(versionRepo),
        fullscreenStateProvider.overrideWith(_FakeFullscreenState.new),
        mediaCacheProvider.overrideWithValue(mediaCache ?? _StubMediaCache()),
        if (clearanceRepo != null)
          webClearanceRepoProvider.overrideWithValue(clearanceRepo),
      ],
      child: TranslationProvider(
        child: MaterialApp(
          navigatorObservers: navigatorObservers,
          // Without an active HeroMode the video surface never becomes
          // "active" and its download stream is never requested.
          home: HeroMode(
            enabled: true,
            child: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reducedMotion),
                child: Scaffold(body: body),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('locking releases the video player without a route change', (
    tester,
  ) async {
    final platform = FakeVideoPlayerPlatform();
    final previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previous);

    await tester.pumpWidget(harness(videoPost));
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
    expect(platform.played, isNotEmpty);
    final player = platform.created.single;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PostMedia)),
    );
    final lock = container.read(appLockProvider.notifier) as _FakeAppLock;
    lock.setLocked(true);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    expect(platform.paused, contains(player));
    expect(platform.disposed, contains(player));
    final creations = platform.created.length;
    await tester.pump(const Duration(seconds: 3));
    expect(platform.created, hasLength(creations));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('lock cover releases viewer keys and stops the slideshow', (
    tester,
  ) async {
    const channel = MethodChannel('io.chaldeaprjkt.boorusphere/volume_keys');
    const codec = StandardMethodCodec();
    final messenger = tester.binding.defaultBinaryMessenger;
    final capture = <bool>[];
    final wakelock = _FakeWakelock();
    final previousWakelock = WakelockPlusPlatformInterface.instance;
    WakelockPlusPlatformInterface.instance = wakelock;
    addTearDown(() {
      WakelockPlusPlatformInterface.instance = previousWakelock;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      capture.add(call.arguments['enabled'] as bool);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(harness(imagePost, viewer: true));
    await tester.pump();
    expect(capture.last, isTrue);
    final page = tester.widget<PageView>(find.byType(PageView)).controller!;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(EnhancedPostViewer)),
    );
    final lock = container.read(appLockProvider.notifier) as _FakeAppLock;
    // The chrome arrives once the surface has landed, so the controls are not
    // on screen until the handover has run.
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(t.viewer.startSlideshow));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    lock.setLocked(true);
    // Dispatch before the viewer rebuilds: the old handler must refuse too.
    await messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(const MethodCall('onVolumeKey', 'up')),
      (_) {},
    );
    await tester.pump();
    expect(capture.last, isFalse);
    expect(wakelock.changes, [true, false]);
    await tester.pump(const Duration(seconds: 10));
    expect(page.page, 0);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    lock.setLocked(false);
    await tester.pump();
    expect(capture.last, isTrue);
    expect(wakelock.changes, [true, false, true]);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(capture.last, isFalse);
  });

  Future<void> expectFastFlingAdvances(
    WidgetTester tester, {
    required SwipeMode mode,
  }) async {
    await tester.pumpWidget(harness(imagePost, viewer: true, swipeMode: mode));
    await tester.pumpAndSettle();
    final page = tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(page.page, 0);

    // A short, quick flick: the release velocity, not the drag distance,
    // is what has to commit the page change. Swiping up / left advances.
    // `fling`'s third argument is the speed in px/s; a natural flick is
    // well past the physics' 400 px/s commit threshold.
    const speed = 2000.0;
    final axis = mode == SwipeMode.vertical
        ? const Offset(0, -300)
        : const Offset(-300, 0);
    await tester.fling(find.byType(PageView), axis, speed);
    await tester.pumpAndSettle();
    expect(page.page, 1, reason: '$mode forward fling must advance');

    await tester.fling(find.byType(PageView), -axis, speed);
    await tester.pumpAndSettle();
    expect(page.page, 0, reason: '$mode backward fling must rewind');
  }

  Future<void> expectBigDeltaDragAdvances(
    WidgetTester tester, {
    required SwipeMode mode,
  }) async {
    await tester.pumpWidget(harness(imagePost, viewer: true, swipeMode: mode));
    await tester.pumpAndSettle();
    final page = tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(page.page, 0);

    // A fast flick arrives as a few large move events: the first one alone
    // crosses both the page drag's and the image's scale recognizer's slop,
    // so arena order decides the gesture. The page must win. A drag starts
    // on the event that accepts it and applies offsets from the next ones,
    // so the remaining moves carry the drag past the 60% commit threshold
    // and the page change does not depend on the release velocity.
    final axis = mode == SwipeMode.vertical
        ? const Offset(0, -800)
        : const Offset(-800, 0);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    await gesture.moveBy(
      axis * 0.375,
      timeStamp: const Duration(milliseconds: 50),
    );
    await gesture.moveBy(
      axis * 0.375,
      timeStamp: const Duration(milliseconds: 100),
    );
    await gesture.moveBy(
      axis * 0.25,
      timeStamp: const Duration(milliseconds: 150),
    );
    await gesture.up(timeStamp: const Duration(milliseconds: 160));
    await tester.pumpAndSettle();
    expect(page.page, 1, reason: '$mode big-delta drag must advance');
  }

  testWidgets('a swipe transfers the hero and player to the visible page', (
    tester,
  ) async {
    final platform = FakeVideoPlayerPlatform();
    final previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previous);
    final cache = _StubMediaCache();
    final pages = [
      imagePost,
      videoPost,
      videoPost.copyWith(id: 4, originalFile: 'https://example.com/b.mp4'),
    ];
    await tester.pumpWidget(
      harness(imagePost, viewer: true, viewerPosts: pages, mediaCache: cache),
    );
    Future<void> swipe(double dx, int index) async {
      await tester.drag(find.byType(PageView).first, Offset(dx, 0));
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      final media = tester.widgetList<PostMedia>(
        find.byType(PostMedia, skipOffstage: false),
      );
      expect(media.singleWhere((m) => m.isCurrentPage!).post, pages[index]);
      for (final item in media) {
        final hero = tester.widget<HeroMode>(
          find.byKey(
            ValueKey('hero_${item.post.id}_test'),
            skipOffstage: false,
          ),
        );
        expect(hero.enabled, item.isCurrentPage);
      }
    }

    await swipe(-80, 0);
    expect(platform.created, isEmpty);
    await swipe(-640, 1);
    expect(platform.created, [1]);
    expect(platform.played, [1]);
    await swipe(-640, 2);
    expect(platform.played, [1, 2]);
    expect(platform.paused, contains(1));
    await swipe(640, 1);
    await swipe(640, 0);
    expect(platform.paused, containsAll([1, 2, 3]));
    expect(cache.cacheCalls, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('scrubbing drains only the latest seek before resuming', (
    tester,
  ) async {
    final platform = _SeekingPlatform();
    final previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previous);
    await tester.pumpWidget(harness(videoPost));
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
    final track = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.slider == true,
    );
    final rect = tester.getRect(track);
    await tester.tapAt(rect.centerLeft + const Offset(2, 0));
    await tester.pump();
    expect(platform.positions, isEmpty);
    final drag = await tester.startGesture(
      rect.centerLeft + const Offset(20, 0),
    );
    for (final delta in [30.0, 35.0, 40.0, 50.0]) {
      await drag.moveBy(Offset(delta, 0));
      await tester.pump();
    }
    await drag.up();
    await tester.pump();
    expect(platform.positions, hasLength(1));
    expect(platform.played, [1]);
    platform.gates.first.complete();
    await tester.pump();
    expect(platform.positions, hasLength(2));
    expect(platform.positions.last, greaterThan(platform.positions.first));
    expect(platform.played, [1]);
    platform.gates.last.complete();
    await tester.pump();
    expect(platform.played, [1, 1]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('horizontal mode commits a single big-delta drag', (
    tester,
  ) async {
    await expectBigDeltaDragAdvances(tester, mode: SwipeMode.horizontal);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('vertical mode commits a single big-delta drag', (tester) async {
    await expectBigDeltaDragAdvances(tester, mode: SwipeMode.vertical);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('horizontal mode commits fast flings', (tester) async {
    await expectFastFlingAdvances(tester, mode: SwipeMode.horizontal);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('vertical mode commits fast flings', (tester) async {
    await expectFastFlingAdvances(tester, mode: SwipeMode.vertical);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('dispatches photo posts to the image renderer', (tester) async {
    await tester.pumpWidget(harness(imagePost));

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byType(PostPlaceholderImage), findsWidgets);
    // The first frame is still the loading state; the retry chrome only
    // shows once the (failing) network image resolves.
    expect(find.text(t.retry), findsNothing);
  });

  testWidgets('dispatches unsupported posts to the external opener', (
    tester,
  ) async {
    await tester.pumpWidget(harness(unknownPost));

    expect(find.byType(InteractiveViewer), findsNothing);
    expect(find.text(t.unsupportedMedia(fileExt: 'zip')), findsOneWidget);
    expect(find.text(t.openExternally), findsOneWidget);
  });

  testWidgets('a zoom reset at rest releases the viewer claim', (tester) async {
    final reset = ValueNotifier<int>(0);
    final zoomChanges = <bool>[];
    addTearDown(reset.dispose);

    await tester.pumpWidget(
      harness(
        imagePost,
        zoomResetSignal: reset,
        onZoomChanged: zoomChanges.add,
      ),
    );

    reset.value++;
    await tester.pump();

    // The image never left fit-to-screen, so nothing else reports it. Without
    // this the viewer would believe it is still zoomed and swallow Back.
    expect(zoomChanges, [false]);
  });

  testWidgets('surfaces the retry banner when playback cannot start', (
    tester,
  ) async {
    await tester.pumpWidget(harness(videoPost));
    // Let `createController`'s cookie lookup settle.
    await tester.pump();
    await tester.pump();

    // The video plugin is unavailable in widget tests, so initialization
    // fails and the viewer has to offer a manual retry.
    expect(find.text(t.loadVideoFailed), findsOneWidget);
    expect(find.text(t.retry), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    // Drain the overlay auto-hide timer so no timers outlive the test.
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets(
    'reduced motion opens the viewer and steps the slideshow by jump',
    (tester) async {
      await tester.pumpWidget(
        harness(imagePost, viewer: true, reducedMotion: true),
      );
      await tester.pump();
      // The details sheet is built with the viewer: a zero snap duration
      // asserts in the DraggableScrollableSheet constructor before anything
      // else runs.
      expect(tester.takeException(), isNull);

      final page = tester.widget<PageView>(find.byType(PageView)).controller!;
      await tester.tap(find.byTooltip(t.viewer.startSlideshow));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      // The default interval is 6 s. The step must jump: a zero-duration
      // animateToPage asserts in the scroll activity it would create.
      await tester.pump(const Duration(seconds: 7));
      expect(page.page, 1);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip(t.viewer.stopSlideshow));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Back mid-double-tap turns the zoom around', (tester) async {
    // The viewer's PageView gives the image tight bounds; the standalone
    // surface collapses to the (never-loading) placeholder's zero size.
    await tester.pumpWidget(harness(imagePost, viewer: true));
    await tester.pump();

    final center = tester.getCenter(find.byType(InteractiveViewer));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    // Mid-flight in the 150 ms double-tap zoom.
    await tester.pump(const Duration(milliseconds: 60));

    final transform = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    expect(transform.value.getMaxScaleOnAxis(), greaterThan(1.01));

    // Back while the zoom is still travelling: the viewer resets the zoom
    // instead of popping, retargeting the same animation from where the
    // image is rather than stacking a second one.
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(navigator.maybePop());
    await tester.pump();
    await tester.pump(AppMotion.durationMedium);
    await tester.pump(const Duration(milliseconds: 20));

    expect(transform.value.getMaxScaleOnAxis(), 1.0);
    expect(find.byType(EnhancedPostViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a covering route stops the slideshow for good', (tester) async {
    await tester.pumpWidget(
      harness(imagePost, viewer: true, navigatorObservers: [appRouteObserver]),
    );
    await tester.pump();
    final page = tester.widget<PageView>(find.byType(PageView)).controller!;
    // The chrome arrives once the surface has landed.
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(t.viewer.startSlideshow));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    // A non-opaque route does not mute the viewer's tickers; the route
    // observer is what tells it to let go.
    final navigator = Navigator.of(
      tester.element(find.byType(EnhancedPostViewer)),
    );
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          opaque: false,
          pageBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    expect(page.page, 0);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    // Uncovering does not resume on its own: playing again is a tap.
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    expect(page.page, 0);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'cold photo view does not trigger a duplicate MediaCache download',
    (tester) async {
      final mediaCache = _StubMediaCache();
      await tester.pumpWidget(harness(imagePost, mediaCache: mediaCache));
      await tester.pump();
      await tester.pump();

      expect(mediaCache.cacheCalls, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'retry banner stays visible after unblurring a corrupt cached file',
    (tester) async {
      final tempDir = Directory.systemTemp.createTempSync(
        'post_media_corrupt_',
      );
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final corrupt = const LocalFileSystem().file(
        '${tempDir.path}/corrupt.jpg',
      )..writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0x00], flush: true);
      const explicitPost = Post(
        id: 4,
        serverId: 'test',
        originalFile: 'https://example.com/explicit.jpg',
        sampleFile: 'https://example.com/explicit-sample.jpg',
        previewFile: 'https://example.com/explicit-preview.jpg',
        rateValue: 'e',
        width: 100,
        height: 100,
      );

      await tester.pumpWidget(
        harness(
          explicitPost,
          viewer: true,
          mediaCache: _StubMediaCache(hit: corrupt),
          contentSetting: const ContentSetting(
            blurExplicit: true,
            blurTimelineOnly: false,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));
      for (var i = 0; i < 20 && find.text(t.retry).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 1));
      }

      expect(find.text(t.retry), findsOneWidget);
      expect(find.text(t.unblur), findsOneWidget);

      await tester.tap(find.text(t.unblur));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text(t.unblur), findsNothing);
      expect(find.text(t.retry), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'bumping clearanceRevision re-requests a failed photo with solved headers',
    (tester) async {
      final clearanceRepo = WebClearanceRepo(null);
      final capturedHeaders = <Map<String, String>>[];
      when(
        () => imageCache.getImageFile(
          imagePost.sampleFile,
          key: any(named: 'key'),
          headers: any(named: 'headers'),
          withProgress: any(named: 'withProgress'),
          maxHeight: any(named: 'maxHeight'),
          maxWidth: any(named: 'maxWidth'),
        ),
      ).thenAnswer((invocation) {
        final headers =
            invocation.namedArguments[#headers] as Map<String, String>? ?? {};
        capturedHeaders.add(Map<String, String>.from(headers));
        if (capturedHeaders.length == 1) {
          return Stream.error(Exception('403'));
        }
        return const Stream.empty();
      });

      await tester.pumpWidget(harness(imagePost, clearanceRepo: clearanceRepo));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(capturedHeaders, hasLength(1));
      expect(find.text(t.retry), findsOneWidget);

      await clearanceRepo.save(
        host: 'example.com',
        userAgent: 'SolvedBrowser/1.0',
        cookies: 'cf_clearance=xyz',
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PostMedia)),
      );
      container.read(clearanceRevisionProvider.notifier).bump();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(capturedHeaders, hasLength(2));
      expect(capturedHeaders.last['user-agent'], 'SolvedBrowser/1.0');
      expect(capturedHeaders.last['cookie'], 'cf_clearance=xyz');
      expect(find.text(t.retry), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'switches a pre-mounted photo page to local file when MediaCache commits',
    (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('post_media_stored_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final staged = const LocalFileSystem().file('${tempDir.path}/staged.jpg')
        ..writeAsBytesSync(const [
          0xFF,
          0xD8,
          0xFF,
          0xE0,
          0x00,
          0x10,
          0x4A,
          0x46,
          0x49,
          0x46,
          0x00,
          0x01,
        ], flush: true);

      final stubCache = _StubMediaCache();
      addTearDown(stubCache.dispose);

      await tester.pumpWidget(harness(imagePost, mediaCache: stubCache));
      await tester.pump();
      await tester.pump();

      expect(
        find.byWidgetPredicate(
          (w) => w is CachedNetworkImage && w.imageUrl == imagePost.sampleFile,
        ),
        findsOneWidget,
      );

      // Simulate precache committing the image bytes into MediaCache while the
      // pre-mounted page is still waiting on its network path.
      stubCache.hit = staged;
      stubCache.emitStored(imagePost.sampleFile);

      await tester.pump();
      await tester.pump();

      expect(
        find.byWidgetPredicate((w) => w is Image && w.image is FileImage),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('short pull-down springs viewer back to rest', (tester) async {
    await tester.pumpWidget(harness(imagePost, viewer: true));
    await tester.pumpAndSettle();

    final restCenter = tester.getCenter(find.byType(InteractiveViewer));
    final gesture = await tester.startGesture(restCenter);
    await gesture.moveBy(const Offset(0, 24));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();

    final draggedCenter = tester.getCenter(find.byType(InteractiveViewer));
    expect(draggedCenter.dy, greaterThan(restCenter.dy));

    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(EnhancedPostViewer), findsOneWidget);
    expect(
      tester.getCenter(find.byType(InteractiveViewer)).dy,
      closeTo(restCenter.dy, 0.5),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('pull-down past threshold dismisses viewer', (tester) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appLockProvider.overrideWith(_FakeAppLock.new),
          settingsRepoProvider.overrideWithValue(UserSettingsRepo(null)),
          contentSettingStateProvider.overrideWith(_FakeContentSettings.new),
          envRepoProvider.overrideWithValue(envRepo),
          versionRepoProvider.overrideWithValue(versionRepo),
          fullscreenStateProvider.overrideWith(_FakeFullscreenState.new),
          mediaCacheProvider.overrideWithValue(_StubMediaCache()),
        ],
        child: TranslationProvider(
          child: MaterialApp(
            navigatorKey: nav,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => EnhancedPostViewer.open(
                  context,
                  index: 0,
                  posts: [imagePost],
                  swipeThreshold: 100.0,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(EnhancedPostViewer), findsOneWidget);

    final center = tester.getCenter(find.byType(InteractiveViewer));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(0, 24));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 140));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(EnhancedPostViewer), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('video plays inside EnhancedPostViewer under reduced motion', (
    tester,
  ) async {
    final platform = FakeVideoPlayerPlatform();
    final previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previous);

    await tester.pumpWidget(
      harness(videoPost, viewer: true, reducedMotion: true),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
    expect(platform.played, isNotEmpty);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('double-tap zoom can be interrupted mid-flight', (tester) async {
    await tester.pumpWidget(harness(imagePost, viewer: true));
    await tester.pump();

    final center = tester.getCenter(find.byType(InteractiveViewer));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    final transform = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    expect(transform.value.getMaxScaleOnAxis(), greaterThan(1.01));

    // Second double-tap mid-flight reverses zoom back toward 1.0.
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pumpAndSettle();

    expect(transform.value.getMaxScaleOnAxis(), 1.0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('pull-down followed by upward cancel does not open details sheet', (
    tester,
  ) async {
    await tester.pumpWidget(harness(imagePost, viewer: true));
    await tester.pumpAndSettle();

    final center = tester.getCenter(find.byType(InteractiveViewer));
    await tester.fling(find.byType(InteractiveViewer), const Offset(0, 60), 50);
    // Simulate dragging down and flicking slightly up without crossing threshold.
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(0, 50));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(0, -15));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.up();
    await tester.pumpAndSettle();

    final sheet = tester.widget<DraggableScrollableSheet>(
      find.byType(DraggableScrollableSheet),
    );
    expect(sheet.controller!.size, closeTo(0.0, 0.01));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('viewer app bar grows under non-linear 2x Android text scaler', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final taggedPost = imagePost.copyWith(
      tagsGeneral: const ['tag_one', 'tag_two', 'tag_three'],
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(600, 1000),
          textScaler: _NonLinearAndroidTextScaler(),
        ),
        child: harness(taggedPost, viewer: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final subtitle = find.text(taggedPost.tagsGeneral.join(' '));
    final capsuleRect = tester.getRect(
      find.ancestor(of: subtitle, matching: find.byType(MediaGlass)).first,
    );
    final subtitleRect = tester.getRect(subtitle);
    // The capsule's floor is one control with its inset; two scaled text
    // lines have to push it past that.
    expect(
      capsuleRect.height,
      greaterThan(DesignTokens.controlHeightMin + DesignTokens.spacingXs * 2),
    );
    expect(subtitleRect.bottom, lessThanOrEqualTo(capsuleRect.bottom));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('large-screen navigation buttons hide during pull-to-dismiss', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final secondPost = makePost(
      id: 2,
      original: 'https://example.test/original2.jpg',
      sample: 'https://example.test/sample2.jpg',
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(900, 600)),
        child: ProviderScope(
          overrides: [
            appLockProvider.overrideWith(_FakeAppLock.new),
            settingsRepoProvider.overrideWithValue(UserSettingsRepo(null)),
            contentSettingStateProvider.overrideWith(_FakeContentSettings.new),
            envRepoProvider.overrideWithValue(envRepo),
            versionRepoProvider.overrideWithValue(versionRepo),
            fullscreenStateProvider.overrideWith(_FakeFullscreenState.new),
            mediaCacheProvider.overrideWithValue(_StubMediaCache()),
          ],
          child: TranslationProvider(
            child: MaterialApp(
              home: EnhancedPostViewer(
                initial: 0,
                posts: [imagePost, secondPost],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final nextButtonFinder = find.byIcon(Icons.keyboard_arrow_right);
    expect(nextButtonFinder, findsOneWidget);
    final visibilityFinder = find.ancestor(
      of: nextButtonFinder,
      matching: find.byType(ChromeVisibility),
    );
    expect(tester.widget<ChromeVisibility>(visibilityFinder).visible, isTrue);

    final center = tester.getCenter(find.byType(InteractiveViewer));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();

    expect(tester.widget<ChromeVisibility>(visibilityFinder).visible, isFalse);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<ChromeVisibility>(visibilityFinder).visible, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  group('clampZoomMatrix', () {
    test('clamps portrait pillarbox margins flush with viewport edges', () {
      const viewport = Size(600, 1000);
      // aspectRatio 0.5 -> fittedW = 500, fittedH = 1000, padX = 50, padY = 0
      final overLeft = Matrix4.identity()
        ..translateByDouble(50.0, 0.0, 0.0, 1.0)
        ..scaleByDouble(2.0, 2.0, 2.0, 1.0);
      final clampedLeft = clampZoomMatrix(overLeft, viewport, 0.5);
      expect(clampedLeft.storage[12], closeTo(-100.0, 0.01));

      final overRight = Matrix4.identity()
        ..translateByDouble(-700.0, 0.0, 0.0, 1.0)
        ..scaleByDouble(2.0, 2.0, 2.0, 1.0);
      final clampedRight = clampZoomMatrix(overRight, viewport, 0.5);
      expect(clampedRight.storage[12], closeTo(-500.0, 0.01));
    });

    test('centers axis when scaled artwork is narrower than viewport', () {
      const viewport = Size(600, 1000);
      // aspectRatio 0.25 -> fittedW = 250, fittedH = 1000. At 2x, 500 <= 600.
      final shifted = Matrix4.identity()
        ..translateByDouble(0.0, 0.0, 0.0, 1.0)
        ..scaleByDouble(2.0, 2.0, 2.0, 1.0);
      final clamped = clampZoomMatrix(shifted, viewport, 0.25);
      expect(clamped.storage[12], closeTo(-300.0, 0.01));
    });

    test('clamps landscape letterbox margins vertically', () {
      const viewport = Size(600, 1000);
      // aspectRatio 2.0 -> fittedW = 600, fittedH = 300, padY = 350.
      // At 4x: fittedH*4 = 1200 > 1000, maxTy = -350*4 = -1400, minTy = 1000 - 650*4 = -1600.
      final overTop = Matrix4.identity()
        ..translateByDouble(0.0, 0.0, 0.0, 1.0)
        ..scaleByDouble(4.0, 4.0, 4.0, 1.0);
      final clampedTop = clampZoomMatrix(overTop, viewport, 2.0);
      expect(clampedTop.storage[13], closeTo(-1400.0, 0.01));
    });
  });
}
