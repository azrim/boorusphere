import 'dart:async';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/favorite_post_repo.dart';
import 'package:boorusphere/domain/repository/version_repo.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/data_backup/data_backup.dart';
import 'package:boorusphere/presentation/provider/post_selection_provider.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/screens/favorites/favorites_page.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mocktail/mocktail.dart';

class Versions extends Mock implements VersionRepo {}

class Cache extends Mock implements DefaultCacheManager {}

class HeldFavorites implements FavoritePostRepo {
  HeldFavorites(Iterable<Post> posts) : data = {for (final p in posts) p.id: p};
  final Map<int, Post> data;
  final gate = Completer<void>();
  bool first = true;
  @override
  Iterable<Post> get() => data.values.toList();
  @override
  Future<void> remove(Post post) async {
    if (first) {
      first = false;
      await gate.future;
    }
    data.remove(post.id);
  }

  @override
  Future<void> save(Post post) async {
    data[post.id] = post;
  }

  @override
  Future<void> clear() async => data.clear();
  @override
  Future<int?> import(String src) async => 0;
  @override
  Future<BackupItem> export() async => const BackupItem('favorites', []);
}

void main() {
  testWidgets('undo waits for the batch removal to finish', (tester) async {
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
    const server = Server(id: 'A', homepage: 'https://a.test');
    final posts = [
      for (var i = 1; i <= 2; i++)
        Post(
          serverId: 'A',
          id: i,
          originalFile: 'https://a.test/$i.jpg',
          previewFile: 'https://a.test/$i.jpg',
          width: 100,
          height: 100,
        ),
    ];
    final repo = HeldFavorites(posts);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepoProvider.overrideWithValue(UserSettingsRepo(null)),
          versionRepoProvider.overrideWithValue(versions),
          serverStateProvider.overrideWithValue([server]),
          favoritePostRepoProvider.overrideWithValue(repo),
        ],
        child: TranslationProvider(
          child: const MaterialApp(home: FavoritesPage()),
        ),
      ),
    );
    await tester.pump();
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(Timeline)),
      listen: false,
    );
    scope.read(postSelectionProvider.notifier).selectAll(posts);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byIcon(Icons.heart_broken_outlined));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text(t.undo));
    await tester.pump();
    repo.gate.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(repo.get().map((post) => post.id), unorderedEquals([1, 2]));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
