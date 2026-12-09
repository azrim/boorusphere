import 'dart:async';

import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/parsed_page.dart';
import 'package:boorusphere/data/repository/booru/entity/tag_info.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/tags_blocker/entity/booru_tag.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/imageboards_repo.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/tags_blocker_state.dart';
import 'package:boorusphere/presentation/screens/home/search/search_bar_controller.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

const _session = SearchSession(serverId: 'S', query: 'cat_ear');
const _server = Server(id: 'S', homepage: 'https://s.test');

class _FakeServerState extends ServerState {
  @override
  Iterable<Server> build() => const [_server];
}

class _FakeTagsBlocker extends TagsBlockerState {
  @override
  Map<int, BooruTag> build() => const {};
}

class _FakeRepo implements ImageboardRepo {
  final gate = Completer<void>();

  @override
  Server get server => _server;

  @override
  Future<ParsedPage> getPage(PageOption option, int index) async =>
      const ParsedPage.empty();

  @override
  Future<TagInfo> getTagInfo(String tag) async => TagInfo(name: tag);

  @override
  Future<Iterable<Suggestion>> getSuggestion(String query) async {
    await gate.future;
    return [Suggestion(query, 1)];
  }
}

void main() {
  late ProviderContainer container;
  late SearchBarController controller;

  setUp(() {
    container = ProviderContainer();
    // The provider is auto-dispose: without a listener the controller would be
    // gone before the test could use it.
    container.listen(searchBarControllerProvider(_session), (_, _) {});
    controller = container.read(searchBarControllerProvider(_session));
  });

  tearDown(() => container.dispose());

  test('several picked tags are appended in the order they were picked', () {
    controller.appendTags(['touhou', 'cat', 'solo']);

    expect(controller.value, 'cat_ear touhou cat solo ');
  });

  test('a tag already in the query is not added twice', () {
    controller.appendTags(['touhou', 'CAT_EAR', 'touhou']);

    expect(controller.value, 'cat_ear touhou ');
  });

  test('appendTypedTags replaces an unfinished single prefix', () {
    controller.textEditingController.text = 'blue_ar';
    controller.appendTypedTags(['blue_archive', 'blue_armband']);

    expect(controller.value, 'blue_archive blue_armband ');
  });

  test(
    'appendTypedTags replaces only the unfinished last word and deduplicates',
    () {
      controller.textEditingController.text = 'cat blue_ar';
      controller.appendTypedTags(['blue_archive', 'CAT', 'blue_armband']);

      expect(controller.value, 'cat blue_archive blue_armband ');
    },
  );

  test('appendTypedTags appends cleanly when ending with a space', () {
    controller.textEditingController.text = 'cat ';
    controller.appendTypedTags(['blue_archive']);

    expect(controller.value, 'cat blue_archive ');
  });

  test('clearing query cancels stale in-flight suggestions', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final repo = _FakeRepo();
    final scoped = ProviderContainer(
      overrides: [
        serverStateProvider.overrideWith(_FakeServerState.new),
        tagsBlockerStateProvider.overrideWith(_FakeTagsBlocker.new),
        suggestionStateProvider.overrideWith(
          () => SuggestionState(session: const SearchSession(serverId: 'S')),
        ),
        imageboardRepoProvider(_server).overrideWithValue(repo),
      ],
    );
    addTearDown(scoped.dispose);
    scoped.listen(suggestionStateProvider, (_, _) {}, fireImmediately: true);
    scoped.listen(
      searchBarControllerProvider(const SearchSession(serverId: 'S')),
      (_, _) {},
    );

    final bar = scoped.read(
      searchBarControllerProvider(const SearchSession(serverId: 'S')),
    );
    bar.open();
    bar.textEditingController.text = 'bl';
    await Future<void>.delayed(const Duration(milliseconds: 350));

    // Clear the query while 'bl' is still on the wire, then type 'ca'.
    bar.clear();
    bar.textEditingController.text = 'ca';
    repo.gate.complete();
    await Future<void>.delayed(Duration.zero);

    expect(scoped.read(suggestionStateProvider).data, isEmpty);
  });
}
