import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:boorusphere/utils/logger.dart';
import 'package:boorusphere/utils/media_file.dart';
import 'package:boorusphere/utils/serial_queue.dart';
import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;

/// Disk cache for media the viewer displayed or streamed.
///
/// The first view streams from the server while the same bytes are written
/// here in the background; the next view is served from the local file. The
/// index is a small JSON document next to the files, so the least recently
/// used entry can be evicted once [maxBytes] is exceeded.
///
/// Files are named after a hash of their URL: a URL can carry a signed query
/// and must not show up in a file name. The index keeps the URL beside the
/// name, so a hash collision can never serve another file.
class MediaCache {
  MediaCache({
    required Dio client,
    required Future<Directory> Function() directory,
    DateTime Function()? now,
    int maxBytes = defaultMaxBytes,
    this.maxConcurrentDownloads = 2,
  }) : _client = client, // ignore: prefer_initializing_formals
       _directory = directory, // ignore: prefer_initializing_formals
       _now = now ?? DateTime.now,
       // A private field cannot be a named initializing formal, and the
       // constructor exposes the budget under its public name.
       _maxBytes = maxBytes; // ignore: prefer_initializing_formals

  /// Five hundred megabytes: a few large posts and the last long video,
  /// with enough headroom that the next view still hits. Kept below a
  /// phone cache budget the system would not want to clear first.
  static const defaultMaxBytes = 512 * 1024 * 1024;

  /// Bounds for a budget chosen in the settings. A cache constructed directly
  /// (tests, tools) may use any budget; the stored setting is the one that has
  /// to stay within a range a phone can actually hold.
  static const minBudgetBytes = 256 * 1024 * 1024;
  static const maxBudgetBytes = 2 * 1024 * 1024 * 1024;

  /// The budget a stored setting allows. Every reader of the setting goes
  /// through here — the cache built at boot, the settings state, and a restore
  /// that hands the running cache a new number — so one archived value cannot
  /// mean a different budget in one of the three.
  static int budgetFrom(int bytes) {
    return bytes.clamp(minBudgetBytes, maxBudgetBytes).toInt();
  }

  static const _indexName = 'index.json';
  static const _indexVersion = 1;

  /// Downloads beyond this are skipped rather than queued: a reader swiping
  /// through media must not have every one of them pulled down at once.
  final int maxConcurrentDownloads;

  final Dio _client;
  final Future<Directory> Function() _directory;
  final DateTime Function() _now;

  int _maxBytes;
  final _entries = <String, _CacheEntry>{};
  final _inflight = <String, Future<File?>>{};

  /// Cancellation handle of every download still running, keyed like
  /// [_entries]. A clear or a repair stops transfers through these, so a
  /// transfer cannot land bytes in a directory that is being emptied.
  final _cancelTokens = <String, CancelToken>{};

  /// Names of the temp files the running transfers are writing. A cancelled
  /// transfer keeps draining its socket for a while, so its partial must not
  /// be pruned while it is still open, and it still takes a slot of
  /// [maxConcurrentDownloads].
  final _activeTemps = <String>{};
  int _activeTransfers = 0;

  /// Distinguishes the temp file of one transfer from another's for the same
  /// URL: a transfer that is still draining after a cancel must not delete the
  /// partial a newer transfer is writing.
  int _transferSeq = 0;

  Directory? _dir;
  bool _loaded = false;
  bool _disposed = false;
  bool _indexDirty = false;
  Timer? _touchFlushTimer;
  final _cleanupTimers = <String, Timer>{};
  final _storedController = StreamController<String>.broadcast();
  int _revision = 0;
  int _clearedRevision = 0;
  final _removedRevisions = <String, int>{};

  /// Broadcasts each URL once its file is committed into this cache.
  Stream<String> get onStored => _storedController.stream;

  /// Revisions of the [cache] calls still running. A removal mark older than
  /// every one of them can no longer answer a revision check, so it is dropped
  /// instead of keeping one entry per cancelled URL for the whole session.
  final _pendingStarts = <int>[];

  /// Serializes index reads and writes: two evictions or a touch and a store
  /// landing at once would otherwise write a stale entry map back.
  final _queue = SerialQueue();

  /// Bytes the cache may hold before the least recently viewed entry is
  /// dropped.
  int get maxBytes => _maxBytes;

  /// Applies a new budget and drops the oldest entries right away, so lowering
  /// the limit does not leave the cache over it until the next download.
  Future<void> applyMaxBytes(int bytes) {
    return _exclusive(() async {
      _maxBytes = bytes;
      await _ensureLoaded();
      await _evictToFit();
      await _writeIndex();
    });
  }

  /// Releases pending timers and listeners when the owning container disposes.
  void dispose() {
    _disposed = true;
    _touchFlushTimer?.cancel();
    _touchFlushTimer = null;
    for (final timer in _cleanupTimers.values) {
      timer.cancel();
    }
    _cleanupTimers.clear();
    if (!_storedController.isClosed) {
      unawaited(_storedController.close());
    }
  }

  /// Key of [url] as it appears on disk. Two independent 64-bit FNV-1a passes
  /// make a collision a practical impossibility without pulling in a hashing
  /// package; the URL in the index is still checked on every lookup.
  static String keyFor(String url) {
    var first = 0xcbf29ce484222325;
    var second = 0x84222325cbf29ce4;
    for (final byte in utf8.encode(url)) {
      first = (first ^ byte) * 0x100000001b3;
      second = (second ^ byte) * 0x100000001b3;
    }
    return first.toUnsigned(64).toRadixString(16).padLeft(16, '0') +
        second.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }

  /// The cached file for [url], or null when it has not been cached yet.
  ///
  /// A hit counts as a use, so the next eviction takes the entry that has
  /// gone unopened the longest instead of one that is being replayed.
  Future<File?> lookup(String url) {
    final key = keyFor(url);
    return _exclusive(() async {
      await _ensureLoaded();
      final entry = _entries[key];
      if (entry == null || entry.url != url) return null;

      final dir = await _ensureDir();
      final file = File(p.join(dir.path, entry.file));
      if (!file.existsSync() || file.lengthSync() != entry.size) {
        _entries.remove(key);
        if (file.existsSync()) {
          try {
            await file.delete();
          } catch (e) {
            mainLog.w('MediaCache: failed to drop ${file.path}', e);
          }
        }
        await _writeIndex();
        return null;
      }

      entry.used = _now().millisecondsSinceEpoch;
      _indexDirty = true;
      _scheduleTouchFlush();
      return file;
    });
  }

  /// Returns the cached file for [url], downloading it first when missing.
  ///
  /// Null means the file was not cached: the response was not media, the
  /// transfer failed, or another download already fills the concurrency
  /// budget. A null never reaches the viewer; playback falls back to the
  /// network stream.
  Future<File?> cache(String url, Map<String, String> headers) async {
    final key = keyFor(url);
    final startedAt = ++_revision;
    _pendingStarts.add(startedAt);
    try {
      File? hit;
      try {
        hit = await lookup(url);
      } catch (e) {
        // An unreadable cache is no reason to skip the download: this call is
        // the one that may be able to rewrite it.
        mainLog.w('MediaCache: failed to read the cache for $key', e);
      }
      if (hit != null) return hit;

      final removedAt = _removedRevisions[key] ?? 0;
      if (_clearedRevision > startedAt || removedAt > startedAt) {
        return null;
      }

      final pending = _inflight[key];
      if (pending != null) return await pending;
      if (_activeTransfers >= maxConcurrentDownloads) return null;

      final token = CancelToken();
      _cancelTokens[key] = token;
      _activeTransfers++;
      final future = _download(key, url, headers, token);
      _inflight[key] = future;
      try {
        return await future;
      } finally {
        _activeTransfers--;
        if (identical(_inflight[key], future)) {
          _inflight.remove(key)?.ignore();
        }
        if (identical(_cancelTokens[key], token)) {
          _cancelTokens.remove(key);
        }
      }
    } finally {
      _pendingStarts.remove(startedAt);
      _trimRemovedRevisions();
    }
  }

  /// Drops the cached copy of [url] and stops a download of it still running.
  ///
  /// The viewer repairs a file by fetching it again: replaying the bytes that
  /// failed would fail the same way, so the stored bytes have to go first.
  Future<void> remove(String url) async {
    final key = keyFor(url);
    _removedRevisions[key] = ++_revision;
    _trimRemovedRevisions();
    _cancelTokens.remove(key)?.cancel();
    _inflight.remove(key)?.ignore();
    await _exclusive(() async {
      _cancelTokens.remove(key)?.cancel();
      _inflight.remove(key)?.ignore();
      await _ensureLoaded();
      final entry = _entries.remove(key);
      if (entry == null) return;

      final dir = await _ensureDir();
      try {
        final file = File(p.join(dir.path, entry.file));
        if (file.existsSync()) await file.delete();
      } catch (e) {
        mainLog.w('MediaCache: failed to remove ${entry.file}', e);
      }
      await _writeIndex();
    });
  }

  /// Stops a download of [url] that has not finished yet.
  ///
  /// Bytes that are already stored stay: this only keeps the cache from
  /// pulling more for a page the viewer has left.
  void cancel(String url) {
    final key = keyFor(url);
    _removedRevisions[key] = ++_revision;
    _trimRemovedRevisions();
    _cancelTokens.remove(key)?.cancel();
    _inflight.remove(key)?.ignore();
  }

  /// Takes over a file another store already holds for [url].
  ///
  /// The image cache keeps the bytes a network image widget just downloaded;
  /// re-fetching the same URL into this cache would spend the network a
  /// second time and keep both copies on disk. The source file is moved into
  /// this cache's directory (renamed when both live on one volume, copied
  /// when they do not) and recorded under the same rules a transfer goes
  /// through: a file that is not media, or one that pushes the cache past
  /// its budget as the largest entry, is dropped instead of stored.
  ///
  /// Returns the file the bytes are now reachable at, or null when the
  /// source was unusable or the store refused the entry.
  Future<File?> adopt(File source, String url) {
    final key = keyFor(url);
    // A clear or an eviction must not race the move: the file could land
    // between the sweep and the index write and be pruned as an orphan.
    return _exclusive(() async {
      try {
        if (!source.existsSync() || source.lengthSync() == 0) return null;
        if (!isMediaFile(source)) return null;
        if (source.lengthSync() > maxBytes) return null;

        await _ensureLoaded();
        final dir = await _ensureDir();
        final extension = p.extension(source.path).toLowerCase();
        final name = '$key${extension.isEmpty ? '.bin' : extension}';
        // A transfer that finished first already recorded the URL.
        final existing = _entries[key];
        if (existing != null) {
          final recorded = File(p.join(dir.path, existing.file));
          if (existing.url == url &&
              recorded.existsSync() &&
              recorded.lengthSync() == existing.size) {
            return recorded;
          }
          _entries.remove(key);
          if (existing.file != name && recorded.existsSync()) {
            try {
              await recorded.delete();
            } catch (e) {
              mainLog.w('MediaCache: failed to drop ${recorded.path}', e);
            }
          }
        }

        final dest = File(p.join(dir.path, name));
        if (dest.existsSync()) await dest.delete();

        try {
          // One volume: the rename is atomic and leaves no second copy.
          await source.rename(dest.path);
        } on FileSystemException {
          // Across volumes a rename is unsupported; the bytes have to be
          // copied, and the source's own store stays the owner of the
          // original file.
          await source.copy(dest.path);
        }

        _entries[key] = _CacheEntry(
          url: url,
          file: name,
          size: dest.lengthSync(),
          used: _now().millisecondsSinceEpoch,
        );
        await _evictToFit();
        await _writeIndex();
        // As with a transfer, the freshly stored entry can be the one the
        // cap evicts when it is the largest thing in the cache.
        if (_entries.containsKey(key)) {
          _cancelTokens.remove(key)?.cancel();
          _inflight.remove(key)?.ignore();
          _emitStored(url);
          return dest;
        }
        if (dest.existsSync()) await dest.delete();
        return null;
      } on Object catch (e, stack) {
        mainLog.w(
          'MediaCache: failed to adopt the cached file for $key',
          e,
          stack,
        );
        return null;
      }
    });
  }

  /// The image store a network image widget writes through.
  ///
  /// Typed as the manager interface so the data layer stays free of the
  /// widget-side package import; the app installs [BooruCacheManager] as the
  /// provider default at boot.
  static BaseCacheManager? imageCacheManager;

  /// [adopt]s whatever the image cache holds for [url].
  ///
  /// A hit is moved out of the image cache (its row goes with the file when
  /// the rename succeeds), so the URL ends up with one disk copy instead of
  /// two. Null answers "nothing to adopt": the image cache has not seen this
  /// URL, or what it holds cannot be replayed as media.
  Future<File?> adoptFromImageCache(String url) async {
    final manager = imageCacheManager;
    if (manager == null) return null;
    try {
      final info = await manager.getFileFromCache(url);
      final file = info?.file;
      if (file == null) return null;
      final adopted = await adopt(file, url);
      // The row goes with the move: on one volume the file is gone from the
      // image cache's directory, on a copy the path now holds bytes this
      // cache owns. Either way the image cache must not keep serving the
      // URL, or its next sweep would report a missing file.
      if (adopted != null) {
        await manager.removeFile(url);
        _scheduleImageCacheCleanup(manager, url);
      }
      return adopted;
    } on Object catch (e) {
      mainLog.w(
        'MediaCache: nothing to adopt from the image cache for '
        '${keyFor(url)}',
        e,
      );
      return null;
    }
  }

  /// Removes every cached file, keeping the directory for the next one.
  Future<void> clear() {
    // Transfers already running would repopulate the directory this sweep is
    // emptying once they finish, possibly after the user has been told the
    // cache is empty. They are stopped before the files go.
    _touchFlushTimer?.cancel();
    _touchFlushTimer = null;
    _indexDirty = false;
    _clearedRevision = ++_revision;
    for (final token in _cancelTokens.values) {
      token.cancel();
    }
    _cancelTokens.clear();
    for (final future in _inflight.values) {
      future.ignore();
    }
    _inflight.clear();
    return _exclusive(() async {
      for (final token in _cancelTokens.values) {
        token.cancel();
      }
      _cancelTokens.clear();
      for (final future in _inflight.values) {
        future.ignore();
      }
      _inflight.clear();
      await _ensureLoaded();
      final dir = await _ensureDir();
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        try {
          await entity.delete();
        } catch (e) {
          mainLog.w('MediaCache: failed to clear ${entity.path}', e);
        }
      }
      _entries.clear();
      _removedRevisions.clear();
      _loaded = false;
      _dir = null;
    });
  }

  /// What the cache currently holds.
  ///
  /// Entries whose file is gone or shortened are dropped first, so the answer
  /// only counts files that can actually be replayed.
  Future<MediaCacheStats> stats() {
    return _exclusive(() async {
      await _ensureLoaded();
      final dir = await _ensureDir();
      final dirPath = dir.path;
      final checks = [
        for (final row in _entries.entries)
          (row.key, row.value.file, row.value.size),
      ];
      final staleKeys = checks.isEmpty
          ? const <String>[]
          : await _findStaleKeys(dirPath, checks);
      var changed = false;
      final dropped = <String>[];
      for (final key in staleKeys) {
        final removed = _entries.remove(key);
        if (removed != null) {
          changed = true;
          dropped.add(removed.file);
        }
      }
      // The row is gone, so the short file it pointed at is an orphan; only
      // the next load would sweep it otherwise, while it keeps taking space.
      for (final name in dropped) {
        try {
          await File(p.join(dirPath, name)).delete();
        } on PathNotFoundException {
          // Already absent on disk.
        } catch (e) {
          mainLog.w('MediaCache: failed to drop $name', e);
        }
      }
      if (changed || _indexDirty) await _writeIndex();
      return MediaCacheStats(
        bytes: _entries.values.fold<int>(0, (sum, entry) => sum + entry.size),
        count: _entries.length,
      );
    });
  }

  Future<File?> _download(
    String key,
    String url,
    Map<String, String> headers,
    CancelToken token,
  ) async {
    File? temp;
    String? tempName;
    try {
      final uri = Uri.tryParse(url);
      if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
        return null;
      }

      // A cache without a writable folder cannot keep anything, so the
      // request is not worth making.
      final dir = await _ensureDir();

      final requestHeaders = <String, String>{
        ...headers,
        HttpHeaders.acceptEncodingHeader: 'identity',
      };
      final res = await _client.get<ResponseBody>(
        url,
        options: Options(
          responseType: ResponseType.stream,
          headers: requestHeaders,
          followRedirects: true,
          validateStatus: (status) => status == 200,
          receiveTimeout: const Duration(seconds: 30),
        ),
        cancelToken: token,
      );
      final body = res.data;
      if (body == null) return null;

      final contentType = res.headers.value(Headers.contentTypeHeader);
      // The page a hotlink-protected booru returns instead of the file is
      // large enough to look like media by size alone; the header and the
      // head bytes are what rule it out.
      if (_isMarkupContentType(contentType)) return null;
      // `-1` means the server did not announce a length at all.
      final declared = body.contentLength;
      if (declared > maxBytes) return null;

      final extension = _extensionFor(uri, contentType);
      // A transfer of the same URL can still be draining after a cancel; the
      // sequence keeps this one's partial on a path of its own.
      tempName = '$key.${++_transferSeq}.part$extension';
      temp = File(p.join(dir.path, tempName));
      _activeTemps.add(tempName);
      if (temp.existsSync()) await temp.delete();

      final sink = temp.openWrite();
      var received = 0;
      try {
        await for (final chunk in body.stream) {
          // The adapter aborts the request on cancellation, but a response
          // that never sends another byte would only notice at its timeout;
          // checking beside each chunk stops the transfer at the first one.
          if (token.isCancelled) return null;
          received += chunk.length;
          // An answer without a length can only be stopped once it is over
          // the cap; keeping the partial file would fill the cache with a
          // file that could never be served whole.
          if (received > maxBytes) return null;
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      // The head check below reads a dozen bytes, so a body that ended before
      // the announced length would still pass as media and then stop
      // midway. A short transfer is rejected here and fetched again.
      final encoding = res.headers
          .value(Headers.contentEncodingHeader)
          ?.trim()
          .toLowerCase();
      final isIdentity =
          encoding == null || encoding.isEmpty || encoding == 'identity';
      if (isIdentity && declared >= 0 && received != declared) {
        mainLog.w('MediaCache: body for $key ended at $received of $declared');
        return null;
      }

      if (!isMediaFile(temp)) {
        mainLog.w('MediaCache: response for $key is not media');
        return null;
      }

      // The viewer may have left while the last bytes were arriving; a
      // transfer stopped before it is stored must not keep its file.
      if (token.isCancelled) return null;

      final name = '$key$extension';
      final dest = await _exclusive<File?>(() async {
        if (token.isCancelled) return null;
        await _ensureLoaded();
        if (token.isCancelled) return null;
        final currentDir = await _ensureDir();
        final existing = _entries[key];
        if (existing != null) {
          final recorded = File(p.join(currentDir.path, existing.file));
          if (existing.url == url &&
              recorded.existsSync() &&
              recorded.lengthSync() == existing.size) {
            return recorded;
          }
          _entries.remove(key);
          if (existing.file != name && recorded.existsSync()) {
            try {
              await recorded.delete();
            } catch (e) {
              mainLog.w('MediaCache: failed to drop ${recorded.path}', e);
            }
          }
        }

        final currentTemp = temp;
        if (currentTemp == null || !currentTemp.existsSync()) return null;

        final target = File(p.join(currentDir.path, name));
        if (target.existsSync()) await target.delete();
        await currentTemp.rename(target.path);
        temp = null;

        _entries[key] = _CacheEntry(
          url: url,
          file: name,
          size: target.lengthSync(),
          used: _now().millisecondsSinceEpoch,
        );
        await _evictToFit();
        await _writeIndex();
        // The freshly stored entry can be the one the cap evicts when it is
        // the largest thing in the cache; the caller then keeps streaming.
        if (_entries.containsKey(key)) {
          _emitStored(url);
          return target;
        }
        try {
          if (target.existsSync()) await target.delete();
        } catch (e) {
          mainLog.w('MediaCache: failed to drop ${target.path}', e);
        }
        return null;
      });
      return dest;
    } on DioException catch (e) {
      if (!CancelToken.isCancel(e)) {
        mainLog.w('MediaCache: failed to fetch $key', e);
      }
      return null;
    } on FileSystemException catch (e) {
      mainLog.w('MediaCache: failed to write the cache for $key', e);
      return null;
    } catch (e, stack) {
      mainLog.w('MediaCache: failed to cache $key', e, stack);
      return null;
    } finally {
      final leftover = temp;
      if (leftover != null && leftover.existsSync()) {
        try {
          await leftover.delete();
        } catch (_) {
          // A partial left behind is pruned on the next load.
        }
      }
      if (tempName != null) _activeTemps.remove(tempName);
    }
  }

  /// Deletes the least recently used entries until the cache fits [maxBytes].
  Future<void> _evictToFit() async {
    final dir = await _ensureDir();
    var total = _entries.values.fold<int>(0, (sum, entry) => sum + entry.size);
    while (total > maxBytes && _entries.isNotEmpty) {
      final oldest = _entries.entries.reduce(
        (a, b) => a.value.used <= b.value.used ? a : b,
      );
      final entry = _entries.remove(oldest.key)!;
      total -= entry.size;
      try {
        final file = File(p.join(dir.path, entry.file));
        if (file.existsSync()) await file.delete();
      } catch (e) {
        // The entry is gone from the index; an undeletable file is pruned as
        // an orphan on the next load.
        mainLog.w('MediaCache: failed to evict ${entry.file}', e);
      }
    }
  }

  /// Drops removal marks no revision check can reach any more.
  ///
  /// A mark is only ever compared against the start of a [cache] call still
  /// running, so the ones older than every such call are dead weight: keeping
  /// them would grow the map by one entry per cancelled URL for the session.
  void _trimRemovedRevisions() {
    if (_removedRevisions.isEmpty) return;
    var oldest = _revision;
    for (final started in _pendingStarts) {
      if (started < oldest) oldest = started;
    }
    _removedRevisions.removeWhere((_, revision) => revision < oldest);
  }

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    // Every reader reaches this behind the serial queue, so one pass is
    // enough; the flag turns true only after the index is in memory, which
    // lets the next reader retry a load that failed instead of serving an
    // empty cache for the rest of the session.

    final dir = await _ensureDir();
    final dirPath = dir.path;
    final indexPath = p.join(dirPath, _indexName);
    final text = await _readIndexText(indexPath);
    if (text != null) {
      try {
        final raw = jsonDecode(text) as Map;
        final entries = raw['entries'] as Map;
        final parsed = <String, _CacheEntry>{};
        final checks = <(String, String, int)>[];
        for (final row in entries.entries) {
          final key = row.key as String;
          final value = row.value as Map;
          final entry = _CacheEntry(
            url: value['url'] as String,
            file: value['file'] as String,
            size: (value['size'] as num).toInt(),
            used: (value['used'] as num).toInt(),
          );
          parsed[key] = entry;
          checks.add((key, entry.file, entry.size));
        }
        // A file the system trimmed, or a crash between the rename and the
        // index write, leaves a row whose bytes do not match. Counting it
        // would charge the budget for a file that cannot be replayed and
        // could evict a live one to make room. The file itself is pruned
        // as an orphan below.
        final staleKeys = checks.isEmpty
            ? const <String>[]
            : await _findStaleKeys(dirPath, checks);
        for (final key in staleKeys) {
          parsed.remove(key);
        }
        _entries.addAll(parsed);
      } catch (e) {
        // An unreadable index is treated as an empty cache: the media files
        // it pointed at become orphans and are pruned below.
        mainLog.w('MediaCache: unreadable index', e);
        _entries.clear();
      }
    }

    await _pruneOrphans();
    await _evictToFit();
    await _writeIndex();
    _loaded = true;
  }

  /// Deletes files the index does not point at, including the partial files a
  /// killed download leaves behind.
  Future<void> _pruneOrphans() async {
    final dir = await _ensureDir();
    final keep = _entries.values.map((entry) => entry.file).toSet();
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final base = p.basename(entity.path);
      if (base == _indexName) continue;
      if (keep.contains(base)) continue;
      if (_activeTemps.contains(base)) continue;
      try {
        await entity.delete();
      } catch (e) {
        mainLog.w('MediaCache: failed to prune ${entity.path}', e);
      }
    }
  }

  void _emitStored(String url) {
    if (_disposed || _storedController.isClosed) return;
    _storedController.add(url);
  }

  void _scheduleTouchFlush() {
    if (_disposed) return;
    _touchFlushTimer?.cancel();
    _touchFlushTimer = Timer(const Duration(milliseconds: 500), () {
      _touchFlushTimer = null;
      if (_disposed || !_indexDirty) return;
      unawaited(
        _exclusive(() async {
          if (_disposed || !_loaded || !_indexDirty) return;
          await _writeIndex();
        }),
      );
    });
  }

  void _scheduleImageCacheCleanup(BaseCacheManager manager, String url) {
    if (_disposed) return;
    final key = keyFor(url);
    _cleanupTimers[key]?.cancel();
    _cleanupTimers[key] = Timer(const Duration(milliseconds: 250), () {
      _cleanupTimers.remove(key);
      if (_disposed) return;
      unawaited(() async {
        try {
          final stale = await manager.getFileFromCache(
            url,
            ignoreMemCache: true,
          );
          if (stale != null && !stale.file.existsSync()) {
            await manager.removeFile(url);
          }
        } on Object catch (_) {}
      }());
    });
  }

  Future<void> _writeIndex() async {
    _touchFlushTimer?.cancel();
    _touchFlushTimer = null;
    try {
      final dir = await _ensureDir();
      final index = File(p.join(dir.path, _indexName));
      final temp = File('${index.path}.tmp');
      await temp.writeAsString(
        jsonEncode({
          'version': _indexVersion,
          'entries': {
            for (final row in _entries.entries) row.key: row.value.toJson(),
          },
        }),
        flush: true,
      );
      await temp.rename(index.path);
      _indexDirty = false;
    } on FileSystemException catch (e) {
      mainLog.w('MediaCache: failed to write the index', e);
    }
  }

  Future<Directory> _ensureDir() async {
    final cached = _dir;
    if (cached != null) return cached;

    final dir = await _directory();
    if (!dir.existsSync()) await dir.create(recursive: true);
    return _dir = dir;
  }

  Future<T> _exclusive<T>(Future<T> Function() action) => _queue.run(action);

  static bool _isMarkupContentType(String? raw) {
    final type = raw?.split(';').first.trim().toLowerCase();
    if (type == null || type.isEmpty) return false;
    return type.startsWith('text/') ||
        type == 'application/json' ||
        type == 'application/xml' ||
        type == 'application/xhtml+xml';
  }

  /// Extension for the cached file: the URL usually names it, and a server
  /// that hides the name behind a query still reports the container.
  static String _extensionFor(Uri uri, String? contentType) {
    const known = {
      '.mp4',
      '.m4v',
      '.mov',
      '.webm',
      '.mkv',
      '.gif',
      '.jpg',
      '.jpeg',
      '.png',
      '.webp',
    };
    final fromUrl = p.extension(uri.path).toLowerCase();
    if (known.contains(fromUrl)) return fromUrl;

    final type = contentType?.split(';').first.trim().toLowerCase();
    return switch (type) {
      'video/mp4' => '.mp4',
      'video/webm' => '.webm',
      'video/quicktime' => '.mov',
      'video/x-matroska' => '.mkv',
      'image/gif' => '.gif',
      'image/jpeg' => '.jpg',
      'image/png' => '.png',
      'image/webp' => '.webp',
      _ => '.bin',
    };
  }
}

/// One reading of the cache: [bytes] on disk across [count] files.
class MediaCacheStats {
  const MediaCacheStats({required this.bytes, required this.count});

  static const empty = MediaCacheStats(bytes: 0, count: 0);

  final int bytes;
  final int count;
}

class _CacheEntry {
  _CacheEntry({
    required this.url,
    required this.file,
    required this.size,
    required this.used,
  });

  final String url;
  final String file;
  final int size;

  /// Milliseconds since the epoch of the last use.
  int used;

  Map<String, Object> toJson() => {
    'url': url,
    'file': file,
    'size': size,
    'used': used,
  };
}

/// Returns the keys whose backing file is missing or has a different byte
/// length than recorded in the index.
Future<List<String>> _findStaleKeys(
  String dirPath,
  List<(String key, String file, int size)> entries,
) => Isolate.run(() => _findStaleKeysSync(dirPath, entries));

List<String> _findStaleKeysSync(
  String dirPath,
  List<(String key, String file, int size)> entries,
) {
  final stale = <String>[];
  for (final (key, name, size) in entries) {
    final file = File(p.join(dirPath, name));
    if (!file.existsSync() || file.lengthSync() != size) {
      stale.add(key);
    }
  }
  return stale;
}

/// Reads the index JSON text when it exists on disk, or null if absent.
Future<String?> _readIndexText(String indexPath) =>
    Isolate.run(() => _readIndexTextSync(indexPath));

String? _readIndexTextSync(String indexPath) {
  final file = File(indexPath);
  if (!file.existsSync()) return null;
  return file.readAsStringSync();
}
