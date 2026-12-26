import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/version_repo.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/favorite_post_state.dart';
import 'package:boorusphere/presentation/provider/post_selection_provider.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/screens/favorites/favorites_page.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mocktail/mocktail.dart';

class Versions extends Mock implements VersionRepo {}

class Cache extends Mock implements DefaultCacheManager {}

void main() {
  testWidgets('cross-server selection and timeline binding', (tester) async {
    final versions = Versions();
    when(() => versions.current).thenReturn(AppVersion.zero);
    final cache = Cache();
    when(
      () => cache.getImageFile(
        any(),
        key: any(named: 'key'),
        headers: any(named: 'headers'),
        withProgress: any(named: 'withProgress'),
        maxHeight: any(named: 'maxHeight'),
        maxWidth: any(named: 'maxWidth'),
      ),
    ).thenAnswer((_) => const Stream.empty());
    CachedNetworkImageProvider.defaultCacheManager = cache;
    final servers = [
      for (final s in ['A', 'B']) Server(id: s, homepage: 'https://$s.test'),
    ];
    final posts = [
      for (final s in servers)
        Post(
          serverId: s.id,
          id: 7,
          originalFile: 'https://${s.id}.test/image.jpg',
          previewFile: 'https://${s.id}.test/t.jpg',
          sampleFile: 'https://${s.id}.test/s.jpg',
          width: 100,
          height: 100,
        ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepoProvider.overrideWithValue(UserSettingsRepo(null)),
          versionRepoProvider.overrideWithValue(versions),
          serverStateProvider.overrideWithValue(servers),
          favoritePostStateProvider.overrideWithValue(posts),
        ],
        child: TranslationProvider(
          child: const MaterialApp(home: FavoritesPage()),
        ),
      ),
    );
    await tester.pump();
    final grid = find.byType(Timeline);
    final container = ProviderScope.containerOf(
      tester.element(grid.first),
      listen: false,
    );
    final scroll = container.read(timelineControllerProvider).scrollController;
    final parent = tester.widget<CustomScrollView>(
      find
          .ancestor(of: grid.first, matching: find.byType(CustomScrollView))
          .first,
    );
    expect(scroll, same(parent.controller));
    expect(scroll.hasClients, isTrue);
    container.read(postSelectionProvider.notifier).select(7);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(tester.getCenter(find.byType(Tab).last));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<Timeline>(grid).posts.first.serverId, 'B');
    expect(
      find.byIcon(Icons.heart_broken_outlined).hitTestable(),
      findsNothing,
    );
    final other = ProviderScope.containerOf(
      tester.element(grid),
      listen: false,
    );
    expect(other.read(postSelectionProvider), isEmpty);
    expect(
      other.read(timelineControllerProvider).scrollController,
      isNot(same(scroll)),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
