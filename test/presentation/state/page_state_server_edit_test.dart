import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/parsed_page.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/entity/tag_info.dart';
import 'package:boorusphere/data/repository/search_history/entity/search_history.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/tags_blocker/entity/booru_tag.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/imageboards_repo.dart';
import 'package:boorusphere/presentation/provider/booru/feed_filter_state.dart';
import 'package:boorusphere/presentation/provider/booru/page_state.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:boorusphere/presentation/provider/search_history_state.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/entity/booru_rating.dart';
import 'package:boorusphere/presentation/provider/settings/entity/server_setting.dart';
import 'package:boorusphere/presentation/provider/settings/entity/ui_setting.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/provider/tags_blocker_state.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

const _a = Server(
  id: 'S',
  homepage: 'https://a.test',
  searchUrl: 'x?tags={tags}&pid={page-id}&limit={post-limit}',
);

/// The same entry after the editor pointed it at another board.
final _b = _a.copyWith(homepage: 'https://b.test');

class _Repo implements ImageboardRepo {
  _Repo(this.server);

  @override
  final Server server;
  final requested = <int>[];

  String get host => Uri.parse(server.homepage).host;

  @override
  Future<ParsedPage> getPage(PageOption option, int index) async {
    requested.add(index);
    return ParsedPage(
      posts: [
        for (final id in [index * 2 + 1, index * 2 + 2]) _post(id),
      ],
      rawCount: 2,
    );
  }

  Post _post(int id) => Post(
    id: id,
    originalFile: 'https://$host/$id.jpg',
    previewFile: 'https://$host/$id.p.jpg',
    width: 10,
    height: 10,
    serverId: 'S',
    tags: const ['ok'],
  );

  @override
  Future<Iterable<Suggestion>> getSuggestion(String query) async => const [];

  @override
  Future<TagInfo> getTagInfo(String tag) async => TagInfo(name: tag);
}

class _Servers extends ServerState {
  @override
  Iterable<Server> build() => [_a];

  /// What [ServerState.edit] leaves behind: the same id, another config.
  void editTo(Server server) => state = [server];
}

class _Setting extends ServerSettingState {
  @override
  ServerSetting build() => const ServerSetting(
    lastActiveId: 'S',
    postLimit: 2,
    searchRating: BooruRating.safe,
  );
}

class _Blocker extends TagsBlockerState {
  @override
  Map<int, BooruTag> build() => {};
}

class _History extends SearchHistoryState {
  @override
  Map<int, SearchHistory> build() => {};

  @override
  Future<void> save(String value, Server server) async {}
}

class _Ui extends UiSettingState {
  _Ui(this.mode);

  final FeedMode mode;

  @override
  UiSetting build() => UiSetting(feedMode: mode);
}

({ProviderContainer container, _Repo a, _Repo b}) _setUp(FeedMode mode) {
  final a = _Repo(_a);
  final b = _Repo(_b);
  final container = ProviderContainer(
    overrides: [
      serverStateProvider.overrideWith(_Servers.new),
      serverSettingStateProvider.overrideWith(_Setting.new),
      tagsBlockerStateProvider.overrideWith(_Blocker.new),
      searchHistoryStateProvider.overrideWith(_History.new),
      uiSettingStateProvider.overrideWith(() => _Ui(mode)),
      hiddenFeedPostKeysProvider.overrideWithValue(const {}),
      pageStateProvider.overrideWith(
        () => PageState(session: const SearchSession(serverId: 'S')),
      ),
      imageboardRepoProvider(_a).overrideWithValue(a),
      imageboardRepoProvider(_b).overrideWithValue(b),
      imageboardRepoProvider(
        _a.copyWith(alias: 'Renamed'),
      ).overrideWithValue(a),
    ],
  );
  addTearDown(container.dispose);
  container.listen(pageStateProvider, (_, _) {}, fireImmediately: true);
  return (container: container, a: a, b: b);
}

List<String> _hosts(ProviderContainer container) => container
    .read(pageStateProvider)
    .data
    .posts
    .map((it) => Uri.parse(it.originalFile).host)
    .toList();

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('editing the server of an infinite feed starts it over', () async {
    final (:container, :a, :b) = _setUp(FeedMode.infinite);
    final page = container.read(pageStateProvider.notifier);

    await page.load();
    (container.read(serverStateProvider.notifier) as _Servers).editTo(_b);
    await _settle();
    await page.loadMore();

    expect(_hosts(container), everyElement('b.test'));
    expect(b.requested.first, 0);
  });

  test(
    'editing the server of a paged feed returns it to the first page',
    () async {
      final (:container, :a, :b) = _setUp(FeedMode.paged);
      final page = container.read(pageStateProvider.notifier);

      await page.load();
      await page.nextPage();
      expect(container.read(pageStateProvider).data.pageIndex, 2);

      (container.read(serverStateProvider.notifier) as _Servers).editTo(_b);
      await _settle();

      expect(b.requested, [0]);
      expect(_hosts(container), everyElement('b.test'));
      expect(container.read(pageStateProvider).data.pageIndex, 1);
    },
  );

  test('renaming the server leaves the feed alone', () async {
    final (:container, :a, :b) = _setUp(FeedMode.paged);
    final page = container.read(pageStateProvider.notifier);

    await page.load();
    (container.read(serverStateProvider.notifier) as _Servers).editTo(
      _a.copyWith(alias: 'Renamed'),
    );
    await _settle();

    expect(a.requested, [0]);
    expect(b.requested, isEmpty);
  });
}
