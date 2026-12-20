import 'dart:io';

import 'package:boorusphere/data/repository/media_cache/media_cache.dart';
import 'package:boorusphere/utils/http/platform_client.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:cached_network_image_ce/cached_network_image.dart'
    hide DefaultCacheManager;
// The package exports its cache manager conditionally, and the analyzer reads
// the stub, which has no HTTP client parameter; the app only runs on Android,
// where the IO implementation is the one exported.
// ignore: implementation_imports
import 'package:cached_network_image_ce/src/cache/default_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The image cache every picture in the app is stored in.
///
/// Every image is stored once, as served: nothing in the app asks for a sized
/// disk copy, so each object is one picture. 7 days keeps the cache an
/// optimisation rather than an archive.
const _maxCacheObjects = 500;
const _stalePeriod = Duration(days: 7);

/// The one image cache in the app.
///
/// [installImageCache] makes it the default of the network image widget, so
/// every image widget — and the viewer's retry, which evicts by URL — reads
/// and writes the same store. The downloader and the settings screen use
/// [instance] directly because they do not go through an image provider.
///
/// Its metadata lives in a Hive box of its own and its files in the temporary
/// directory, so a cache lookup is a Dart map read rather than a database
/// query over a platform channel. Images download through the same platform
/// client as the API, so they share its connection pool.
class BooruCacheManager extends DefaultCacheManager {
  BooruCacheManager._()
    : super(
        stalePeriod: _stalePeriod,
        maxNrOfCacheObjects: _maxCacheObjects,
        httpClientFactory: createPlatformClient,
      );

  static final BooruCacheManager instance = BooruCacheManager._();
}

/// Points every network image at [BooruCacheManager].
///
/// Without this the package falls back to its own [DefaultCacheManager], whose
/// 200-object default is not the policy this app declares.
void installImageCache() {
  CachedNetworkImageProvider.defaultCacheManager = BooruCacheManager.instance;
  // The media cache adopts a URL's bytes from here instead of downloading
  // them a second time.
  MediaCache.imageCacheManager = BooruCacheManager.instance;
}

/// The keys older builds stored images under: the package default, then the
/// app's own SQLite-backed store.
const _legacyCacheKeys = ['libCachedImageData', 'boorusphere_cache'];

/// Removes the image caches older builds stored.
///
/// Nothing reads them any more; leaving them would keep their files in the
/// cache directory until the system trims it, and their SQLite databases in
/// app storage for good. Each store kept its files under its key in the
/// temporary directory, its index in `databases/<key>.db` beside the support
/// directory, and, on builds that migrated from a JSON index, `<key>.json` in
/// the support directory.
Future<void> discardLegacyImageCache({
  Future<Directory> Function()? temporaryDirectory,
  Future<Directory> Function()? supportDirectory,
}) async {
  try {
    final temp = await (temporaryDirectory ?? getTemporaryDirectory)();
    final support =
        await (supportDirectory ?? getApplicationSupportDirectory)();
    final databases = p.join(p.dirname(support.path), 'databases');

    var removed = false;
    for (final key in _legacyCacheKeys) {
      final files = Directory(p.join(temp.path, key));
      if (files.existsSync()) {
        await files.delete(recursive: true);
        removed = true;
      }
      for (final path in [
        for (final suffix in ['', '-journal', '-wal', '-shm'])
          p.join(databases, '$key.db$suffix'),
        p.join(support.path, '$key.json'),
      ]) {
        final file = File(path);
        if (file.existsSync()) {
          await file.delete();
          removed = true;
        }
      }
    }
    if (removed) {
      mainLog.i('Cache: removed the legacy image cache');
    }
  } catch (e, stack) {
    mainLog.w('Cache: failed to remove the legacy image cache', e, stack);
  }
}
