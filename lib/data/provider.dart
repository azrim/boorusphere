import 'dart:convert';
import 'dart:io';

import 'package:boorusphere/data/dio/app_dio.dart';
import 'package:boorusphere/data/repository/app_lock/secure_app_lock_repo.dart';
import 'package:boorusphere/data/repository/media_cache/media_cache.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/data/repository/web_clearance/web_clearance_repo.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/app_lock_repo.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'provider.g.dart';

@Riverpod(keepAlive: true)
CookieJar cookieJar(Ref ref) {
  return CookieJar();
}

Future<CookieJar> provideCookieJar() async {
  final dir = await getApplicationDocumentsDirectory();
  return PersistCookieJar(storage: FileStorage(path.join(dir.path, 'cookies')));
}

@Riverpod(keepAlive: true)
Map<String, Server> defaultServers(Ref ref) {
  return {};
}

Future<Map<String, Server>> provideDefaultServers() async {
  final json = await rootBundle.loadString('assets/servers.json');
  final servers = jsonDecode(json) as List;
  return Map.fromEntries(
    servers.map((it) {
      final value = Server.fromJson(it);
      return MapEntry(value.key, value);
    }),
  );
}

/// Kept alive for the whole session: every request goes through this client,
/// and a client per fetch would drop the HTTP connection pool (a fresh TLS
/// handshake per page) and leave its sockets to the garbage collector.
@Riverpod(keepAlive: true)
Dio dio(Ref ref) {
  final cookieJar = ref.watch(cookieJarProvider);
  final envRepo = ref.watch(envRepoProvider);
  final clearance = ref.watch(webClearanceRepoProvider);
  final client = AppDio(
    cookieJar: cookieJar,
    envRepo: envRepo,
    clearance: clearance,
  );
  ref.onDispose(() => client.close(force: true));
  return client;
}

/// The clearances solved in the in-app browser, read on every request.
@Riverpod(keepAlive: true)
WebClearanceRepo webClearanceRepo(Ref ref) {
  return WebClearanceRepo.open();
}

/// Bumped whenever the in-app browser hands the client a new clearance.
///
/// The repo answers [WebClearanceRepo.forHost] from a snapshot it parsed once,
/// and the dio interceptors read the repo live on every request; the readers
/// that are not live are the image-header family, which captures the UA and
/// the cookies at build time. Watching this counter is what lets those
/// elements rebuild with the pair that actually clears the challenge instead
/// of replaying the pre-clearance headers until the screen is remounted.
@Riverpod(keepAlive: true)
class ClearanceRevision extends _$ClearanceRevision {
  @override
  int build() => 0;

  void bump() => state++;
}

/// The disk cache media from the viewer is replayed from.
///
/// Kept alive so the index and the background downloads survive a page change,
/// and so clearing it from the settings empties the same instance the viewer
/// reads from.
@Riverpod(keepAlive: true)
MediaCache mediaCache(Ref ref) {
  final client = ref.watch(dioProvider);
  final settings = ref.watch(settingsRepoProvider);
  final cache = MediaCache(
    client: client,
    directory: () async {
      final supportRoot = await getApplicationSupportDirectory();
      final dir = Directory(path.join(supportRoot.path, 'media'));
      // Migrate from the OS cache directory to app support so OS/OEM cache
      // sweeps do not wipe viewer media that has its own LRU budget and clear
      // control.
      if (!dir.existsSync()) {
        final cacheRoot = await getApplicationCacheDirectory();
        final oldMedia = Directory(path.join(cacheRoot.path, 'media'));
        final oldLegacy = Directory(path.join(cacheRoot.path, 'videos'));
        final source = oldMedia.existsSync()
            ? oldMedia
            : (oldLegacy.existsSync() ? oldLegacy : null);
        if (source != null) {
          try {
            await source.rename(dir.path);
          } catch (e) {
            mainLog.w('MediaCache: failed to move the cache directory', e);
          }
        }
      }
      return dir;
    },
    maxBytes: MediaCache.budgetFrom(
      settings.get(Setting.videoCacheMaxBytes, or: MediaCache.defaultMaxBytes),
    ),
  );
  ref.onDispose(cache.dispose);
  return cache;
}

/// The PIN verifier and lock preferences, read from secure storage at boot.
///
/// Kept alive so every screen sees the same in-memory copy after a write, and
/// overridden in [main] with the instance boot already had to read.
@Riverpod(keepAlive: true)
AppLockRepo appLockRepo(Ref ref) {
  throw UnimplementedError('must be initialized manually');
}

Future<AppLockRepo> provideAppLockRepo() {
  return SecureAppLockRepo.open();
}
