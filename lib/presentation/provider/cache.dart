import 'dart:io';

import 'package:boorusphere/data/repository/media_cache/media_cache.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The image cache every picture in the app is stored in.
///
/// A plain [CacheManager] cannot resize: `cached_network_image` requires an
/// [ImageCacheManager] for `maxWidthDiskCache`/`maxHeightDiskCache`, and every
/// sized read stores the plain original next to one PNG variant per size. The
/// object cap therefore covers roughly two objects per sized preview, so 500
/// objects keep about 250 previews; 7 days keeps the cache an optimisation
/// rather than an archive.
const _cacheKey = 'boorusphere_cache';
const _maxCacheObjects = 500;
const _stalePeriod = Duration(days: 7);

/// The one image cache in the app.
///
/// [installImageCache] makes it the default of `cached_network_image`, so every
/// image widget — and the viewer's retry, which evicts by URL — reads and
/// writes the same store. The downloader and the settings screen use [instance]
/// directly because they do not go through an image provider.
class BooruCacheManager extends CacheManager with ImageCacheManager {
  BooruCacheManager._()
    : super(
        Config(
          _cacheKey,
          stalePeriod: _stalePeriod,
          maxNrOfCacheObjects: _maxCacheObjects,
        ),
      );

  static final BooruCacheManager instance = BooruCacheManager._();

  /// Removes [url] from the store together with the resized copies derived
  /// from it.
  ///
  /// A widget that passes `maxWidthDiskCache`/`maxHeightDiskCache` stores its
  /// variant under a `resized_...` key beside the original, and [removeFile]
  /// only drops the base key. Without the variants a retry would still be
  /// answered from the old bytes, and their disk space would stay until the
  /// stale sweep.
  Future<void> evictWithVariants(String url) async {
    await removeFile(url);
    try {
      final repo = config.repo;
      await repo.open();
      for (final object in await repo.getAllObjects()) {
        if (!object.key.startsWith('resized') || object.url != url) continue;
        final file = await config.fileSystem.createFile(object.relativePath);
        if (file.existsSync()) await file.delete();
        final id = object.id;
        if (id != null) await repo.delete(id);
      }
    } on Object catch (e) {
      mainLog.w(
        'Cache: failed to remove the resized copies of '
        '${MediaCache.keyFor(url)}',
        e,
      );
    }
  }
}

/// Points every network image at [BooruCacheManager].
///
/// Without this the package falls back to its own [DefaultCacheManager], whose
/// 200-object/30-day defaults are not the policy this app declares.
void installImageCache() {
  CachedNetworkImageProvider.defaultCacheManager = BooruCacheManager.instance;
  // The media cache adopts a URL's bytes from here instead of downloading
  // them a second time.
  MediaCache.imageCacheManager = BooruCacheManager.instance;
}

/// Removes the image cache older builds stored through the package default.
///
/// Nothing reads it any more; leaving it would keep its files in the cache
/// directory until the system trims it. The legacy manager empties its
/// database rows before the directory and any untracked files are removed. It
/// is the package's process-wide singleton, so it is left open: closing it
/// would hand a closed database to whatever reaches for the default manager
/// later in the session.
Future<void> discardLegacyImageCache({
  Future<Directory> Function()? temporaryDirectory,
  BaseCacheManager Function()? createLegacyManager,
}) async {
  try {
    final root = await (temporaryDirectory ?? getTemporaryDirectory)();
    final legacy = Directory(p.join(root.path, DefaultCacheManager.key));
    if (!legacy.existsSync()) return;
    final hadFiles = legacy.listSync().isNotEmpty;
    if (hadFiles) {
      await (createLegacyManager ?? DefaultCacheManager.new)().emptyCache();
    }
    if (legacy.existsSync()) {
      await legacy.delete(recursive: true);
    }
    if (hadFiles) {
      mainLog.i('Cache: removed the legacy image cache');
    }
  } catch (e, stack) {
    mainLog.w('Cache: failed to remove the legacy image cache', e, stack);
  }
}
