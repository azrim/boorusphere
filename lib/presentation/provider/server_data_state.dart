import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_cache.dart';
import 'package:boorusphere/presentation/provider/booru/tag_info_cache.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'server_data_state.g.dart';

@Riverpod(keepAlive: true)
class ServerState extends _$ServerState {
  @override
  Iterable<Server> build() {
    // populate later
    return [];
  }

  ServerSettingState get settings =>
      ref.read(serverSettingStateProvider.notifier);

  Future<void> populate({bool seedDefaults = true}) async {
    final serverSetting = ref.read(serverSettingStateProvider);
    final repo = ref.read(serverRepoProvider);
    await repo.populate(seedDefaults: seedDefaults);
    state = repo.servers;

    // An empty or stale id would leave the home session pointing at a server
    // that no longer exists; every lookup would then have to guess.
    if (state.isNotEmpty &&
        !state.any((it) => it.id == serverSetting.lastActiveId)) {
      final server = state.firstWhere(
        (it) => it.id.startsWith('Safe'),
        orElse: () => state.first,
      );
      await settings.setLastActiveId(server.id);
    }
  }

  /// Adds a server, refusing a name that resolves to an existing key.
  ///
  /// The key is derived from the name, so "My Site", "My-Site" and "my_site"
  /// all address the same entry, so saving one of them would replace the
  /// existing server, credentials included, without a word.
  ///
  /// The stored entries are what a save would replace, so they are checked
  /// rather than [state]: a boot whose [populate] failed after the box opened
  /// leaves [state] empty while the box still holds every server.
  Future<void> add(Server data) async {
    final repo = ref.read(serverRepoProvider);
    if (repo.servers.any((it) => it.key == data.key)) {
      throw ServerAlreadyExistsException(data);
    }

    await repo.add(data);
    state = repo.servers;

    // A boot that could not open the server box starts with an empty list, so
    // the session has no id to point at. The server just added is the only one
    // the timeline could show, so it is adopted instead of leaving the session
    // stuck on an id that resolves to no server.
    final lastActiveId = ref.read(serverSettingStateProvider).lastActiveId;
    if (!state.any((it) => it.id == lastActiveId)) {
      await settings.setLastActiveId(data.id);
    }
  }

  Future<void> remove(Server data) async {
    if (state.length == 1) {
      throw Exception('Last server cannot be deleted');
    }

    final repo = ref.read(serverRepoProvider);
    await repo.remove(data);
    state = repo.servers;
    ref.read(suggestionCacheProvider).forgetServer(data.id);
    ref.read(tagInfoCacheProvider).forgetServer(data.id);
    await _retainClearances();

    // The removed server may be the one the session points at. Leaving its id
    // behind makes every lookup silently fall back to the first server, so the
    // next fetch answers from a different booru than the one on screen.
    if (state.isNotEmpty &&
        ref.read(serverSettingStateProvider).lastActiveId == data.id) {
      await settings.setLastActiveId(state.first.id);
    }
  }

  Future<void> edit(Server from, Server to) async {
    final repo = ref.read(serverRepoProvider);
    await repo.edit(from, to);
    state = repo.servers;

    // The id survives an edit, so answers remembered under it would keep
    // describing the old engine, address or credentials.
    ref.read(suggestionCacheProvider).forgetServer(from.id);
    ref.read(tagInfoCacheProvider).forgetServer(from.id);
  }

  /// Drops the browser sessions no server in the list belongs to any more.
  ///
  /// A session carries the browser's agent and cookies onto every request to
  /// its host; a server added again later would otherwise inherit the one
  /// solved for the server that was removed. The sessions are a convenience,
  /// so a failure here never fails the list change.
  Future<void> _retainClearances() async {
    try {
      final origins = <Uri>[
        for (final server in state)
          for (final address in [server.homepage, server.apiAddress])
            ?_originOf(address),
      ];
      await ref.read(webClearanceRepoProvider).retainSites(origins);
    } catch (e, stack) {
      mainLog.w('ServerState: failed to drop stale web clearances', e, stack);
    }
  }

  static Uri? _originOf(String address) {
    final raw = address.trim();
    if (raw.isEmpty) return null;
    final uri = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
    return uri == null || uri.host.isEmpty ? null : uri;
  }

  Future<void> reset() async {
    final repo = ref.read(serverRepoProvider);
    await repo.reset();
    state = repo.servers;
    ref.read(suggestionCacheProvider).clear();
    ref.read(tagInfoCacheProvider).clear();
    await _retainClearances();
    if (state.isNotEmpty) {
      await settings.setLastActiveId(state.first.id);
    }
  }
}

/// Raised when a server name collides with an existing entry.
class ServerAlreadyExistsException implements Exception {
  const ServerAlreadyExistsException(this.server);

  final Server server;

  @override
  String toString() => 'ServerAlreadyExistsException(${server.key})';
}

extension ServerDataListExt on Iterable<Server> {
  /// Resolves [id] to the server carrying it.
  ///
  /// An unknown id yields [or], or [Server.empty] when none is given: silently
  /// answering with the first server would point a session at a booru the user
  /// never picked.
  Server getById(String id, {Server? or}) {
    return firstWhere((it) => it.id == id, orElse: () => or ?? Server.empty);
  }
}
