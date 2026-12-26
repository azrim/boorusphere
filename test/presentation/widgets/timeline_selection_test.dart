import 'dart:ui' as ui;

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/version_repo.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/post_selection_provider.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
// FileInfo requires package:file's File.
// ignore: depend_on_referenced_packages
import 'package:file/memory.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mocktail/mocktail.dart';

class _MockVersionRepo extends Mock implements VersionRepo {}

class _MockImageCache extends Mock implements DefaultCacheManager {}

const double _ringWidth = 3.0;

Post _post(int id) => Post(
  id: id,
  serverId: 'test',
  originalFile: 'https://example.com/$id.jpg',
  sampleFile: 'https://example.com/$id.sample.jpg',
  previewFile: 'https://example.com/$id.preview.jpg',
  rateValue: 'g',
  score: 12,
  width: 100,
  height: 100,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final posts = [_post(1), _post(2)];

  setUp(() {
    final imageCache = _MockImageCache();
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
    CachedNetworkImageProvider.defaultCacheManager = imageCache;
  });

  final versionRepo = _MockVersionRepo();

  Widget harness({bool reducedMotion = false, List<Post>? images}) {
    when(() => versionRepo.current).thenReturn(AppVersion.zero);
    return ProviderScope(
      overrides: [
        settingsRepoProvider.overrideWithValue(UserSettingsRepo(null)),
        versionRepoProvider.overrideWithValue(versionRepo),
      ],
      child: TranslationProvider(
        child: MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: reducedMotion),
              child: Scaffold(
                body: CustomScrollView(
                  slivers: [Timeline(posts: images ?? posts)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Rect tile(WidgetTester tester, int index) =>
      tester.getRect(find.byType(Hero).at(index));

  double opacityOver(WidgetTester tester, Finder subject) {
    return tester
        .renderObject<RenderAnimatedOpacity>(
          find
              .ancestor(of: subject, matching: find.byType(AnimatedOpacity))
              .first,
        )
        .opacity
        .value;
  }

  final ring = find.byWidgetPredicate((widget) {
    if (widget is! DecoratedBox) return false;
    final decoration = widget.decoration;
    if (decoration is! BoxDecoration) return false;
    final border = decoration.border;
    return border is Border && border.top.width == _ringWidth;
  });

  Future<void> selectFirst(WidgetTester tester) async {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Timeline)),
    );
    container.read(postSelectionProvider.notifier).toggle(posts.first.id);
    await tester.pump();
  }

  testWidgets('blurred strips keep their ratio in a single bounded decode', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final file = MemoryFileSystem().file('strip.png');
    await tester.runAsync(() async {
      final fixture = await createTestImage(width: 300, height: 3000);
      final data = await fixture.toByteData(format: ui.ImageByteFormat.png);
      fixture.dispose();
      file.writeAsBytesSync(data!.buffer.asUint8List());
    });
    final cache = _MockImageCache();
    var reads = 0;
    when(
      () => cache.getImageFile(
        any(),
        key: any(named: 'key'),
        headers: any(named: 'headers'),
        withProgress: any(named: 'withProgress'),
        maxHeight: any(named: 'maxHeight'),
        maxWidth: any(named: 'maxWidth'),
      ),
    ).thenAnswer((call) {
      reads++;
      return Stream.value(
        FileInfo(
          file,
          FileSource.Cache,
          DateTime.now(),
          call.positionalArguments.first as String,
        ),
      );
    });
    CachedNetworkImageProvider.defaultCacheManager = cache;
    final images = [
      _post(31).copyWith(width: 300, height: 3000),
      _post(32).copyWith(width: 300, height: 3000, rateValue: 'e'),
    ];
    await tester.pumpWidget(harness(images: images));
    final frames = find.byType(RawImage);
    for (var i = 0; i < 100 && frames.evaluate().length < 2; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(AppMotion.durationMedium);
    expect(frames, findsNWidgets(2));
    for (final raw in tester.widgetList<RawImage>(frames)) {
      expect(raw.image!.width * 10, raw.image!.height);
      expect(raw.image!.height, lessThanOrEqualTo(460));
      expect(raw.fit, BoxFit.cover);
    }
    expect(
      tester
          .widgetList<ImageFiltered>(find.byType(ImageFiltered))
          .where((it) => it.enabled),
      hasLength(1),
    );
    expect(reads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(harness(images: images));
    expect(frames, findsNWidgets(2));
    expect(reads, 2);
  });

  testWidgets('picking a tile settles it inside its own slot', (tester) async {
    await tester.pumpWidget(harness());
    await tester.pump();
    final rest = tile(tester, 0);
    final neighbour = tile(tester, 1);

    await selectFirst(tester);
    await tester.pump(AppMotion.durationMicro);

    final picked = tile(tester, 0);
    expect(picked.width / rest.width, closeTo(AppMotion.pickScale, 0.01));
    expect(picked.center, rest.center);
    expect(tile(tester, 1), neighbour);
  });

  testWidgets('the corner check hands over from the rating tab, not over it', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    await tester.pump();

    // `g` parses as questionable, so the corner tab reads Q.
    final ratingTab = find.text('Q');
    expect(opacityOver(tester, ratingTab.first), 1.0);
    expect(opacityOver(tester, find.byIcon(Icons.check).first), 0.0);
    expect(opacityOver(tester, ring.first), 0.0);

    await selectFirst(tester);
    await tester.pump(AppMotion.durationMicro);

    expect(opacityOver(tester, ratingTab.first), 0.0);
    expect(opacityOver(tester, find.byIcon(Icons.check).first), 1.0);
    expect(opacityOver(tester, ring.first), 1.0);
  });

  testWidgets('the ring is drawn on the tile edge, outside the clip', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    await tester.pump();
    await selectFirst(tester);
    await tester.pump(AppMotion.durationMicro);

    final ringRect = tester.getRect(ring.first);
    final tileRect = tile(tester, 0);
    expect(ringRect.width, closeTo(tileRect.width, 0.01));
    expect(ringRect.height, closeTo(tileRect.height, 0.01));
  });

  testWidgets('reduced motion drops the settle and keeps the fade', (
    tester,
  ) async {
    await tester.pumpWidget(harness(reducedMotion: true));
    await tester.pump();
    final rest = tile(tester, 0);

    await selectFirst(tester);
    expect(
      tile(tester, 0).width / rest.width,
      closeTo(AppMotion.pickScale, 0.01),
    );

    await tester.pump(const Duration(milliseconds: 60));
    final fading = opacityOver(tester, ring.first);
    expect(fading, greaterThan(0.0));
    expect(fading, lessThan(1.0));

    await tester.pump(AppMotion.durationFade);
    expect(opacityOver(tester, ring.first), 1.0);
  });
}
