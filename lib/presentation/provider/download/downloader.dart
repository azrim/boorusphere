import 'dart:io';

import 'package:boorusphere/data/dio/headers_factory.dart';
import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/downloads/download_folder.dart';
import 'package:boorusphere/data/repository/downloads/download_sidecar.dart';
import 'package:boorusphere/data/repository/downloads/download_status_mapper.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_entry.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_progress.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/pigeon/native_downloader.pi.dart';
import 'package:boorusphere/pigeon/storage_util.pi.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/provider/cache.dart';
import 'package:boorusphere/presentation/provider/download/download_state.dart';
import 'package:boorusphere/presentation/provider/download/downloader_handle.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/download_setting_state.dart';
import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:boorusphere/utils/apk_file.dart';
import 'package:boorusphere/utils/extensions/string.dart';
import 'package:boorusphere/utils/http/cookies.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:boorusphere/utils/serial_queue.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'downloader.g.dart';

/// Kept alive for the session: the object is a stateless facade over [Ref] and
/// every caller only reads it, so an auto-disposed element would be gone by the
/// first await inside a download and the next ref.read would throw.
@Riverpod(keepAlive: true)
Downloader downloader(Ref ref) {
  return Downloader(ref);
}

class Downloader {
  Downloader(this.ref);

  final Ref ref;

  /// Prefix of the task ids minted for downloads served from the image cache.
  /// They have no native task behind them, so every platform call that takes a
  /// task id has to be skipped for them.
  static const _cacheTaskPrefix = 'cache_';

  /// Prefix of the task ids minted by the batch path, which writes its files
  /// itself and never enqueues anything the plugin could pause or resume.
  static const _batchTaskPrefix = 'batch_';

  /// Whether [id] belongs to a task the download plugin knows about.
  static bool _hasNativeTask(String id) =>
      !id.startsWith(_cacheTaskPrefix) && !id.startsWith(_batchTaskPrefix);

  /// Names a download has claimed but not published as an entry yet, so two
  /// downloads started in the same frame cannot settle on one name.
  final _reservedNames = <String>{};

  /// Ids whose resume call is still in the channel, so a second tap cannot
  /// start a second native task for the same paused download.
  final _resuming = <String>{};

  /// Ids whose retry call is still in flight, so concurrent retries cannot
  /// spawn duplicate native tasks or entries for the same row.
  final _retrying = <String>{};

  /// Ids canceled or cleared while a native rekey (`resume` or `retry`) was in
  /// flight, so the returning continuation cleans up the replacement task
  /// instead of reviving the row.
  final _abortedRekeys = <String>{};

  /// In-flight [settleCompleted] calls keyed by task id so concurrent callers
  /// (e.g. a listener event and [pause]) share one validation pass.
  final _settling = <String, Future<bool>>{};

  /// Original download URLs remembered across native task removal when
  /// [settleCompleted] rejects a task, so [retry] can re-enqueue variant URLs.
  final _rejectedUrls = <String, String>{};

  static const _maxEarlyEvents = 64;

  /// Serializes native progress callbacks, catch-up scans and newly started
  /// task reconciliation so fast completion/failure events cannot be dropped or
  /// overwritten while an entry write is in flight.
  final _progressQueue = SerialQueue();

  /// Latest progress event for a task id whose [DownloadEntry] was not yet
  /// published when the event arrived.
  final _earlyEvents = <String, DownloadProgress>{};

  void enqueueProgressEvent(DownloadProgress progress) {
    _progressQueue.run(() => _handleProgress(progress));
  }

  Future<void> enqueueCatchUp() {
    return _progressQueue.run(catchUp);
  }

  Future<void> reconcileStartedTask(
    String taskId, {
    int defaultProgress = 0,
  }) async {
    try {
      final early =
          _earlyEvents.remove(taskId) ??
          ref.read(downloaderHandleProvider).takeBuffered(taskId);
      if (early != null) {
        await _progressQueue.run(() => _handleProgress(early));
      }

      final afterEarly = ref
          .read(downloadProgressStateProvider)
          .getById(taskId);
      if (afterEarly.status.isEmpty && _hasNativeTask(taskId)) {
        final task = await _taskById(taskId);
        if (task != null &&
            task.status != NativeDownloadStatus.undefined &&
            task.status != NativeDownloadStatus.enqueued) {
          final status = downloadStatusOf(task.status);
          final normalizedProgress = (task.progress < 0 || task.progress > 100)
              ? (status.isDownloaded ? 100 : -1)
              : task.progress;
          final snapshot = DownloadProgress(
            id: taskId,
            status: status,
            progress: normalizedProgress,
            timestamp: DateTime.now().millisecondsSinceEpoch,
          );
          await _progressQueue.run(() => _handleProgress(snapshot));
        }
      }

      final current = ref.read(downloadProgressStateProvider).getById(taskId);
      if (current.status.isEmpty) {
        await ref
            .read(downloadProgressStateProvider.notifier)
            .update(
              DownloadProgress(
                id: taskId,
                status: DownloadStatus.pending,
                progress: defaultProgress,
                timestamp: DateTime.now().millisecondsSinceEpoch,
              ),
            );
      }
    } catch (e, stack) {
      mainLog.e(
        'Downloader: failed to record the pending state of $taskId',
        e,
        stack,
      );
    }
  }

  void _stashEarlyEvent(DownloadProgress progress) {
    if (_earlyEvents.length >= _maxEarlyEvents &&
        !_earlyEvents.containsKey(progress.id)) {
      _earlyEvents.remove(_earlyEvents.keys.first);
    }
    _earlyEvents[progress.id] = progress;
  }

  void _discardEarlyEvent(String id) {
    _earlyEvents.remove(id);
    ref.read(downloaderHandleProvider).discardBuffered(id);
  }

  Future<void> _handleProgress(DownloadProgress progress) async {
    if (ref.read(downloadEntryStateProvider).getById(progress.id).id.isEmpty) {
      _stashEarlyEvent(progress);
      return;
    }

    final current = ref
        .read(downloadProgressStateProvider)
        .getById(progress.id);

    // Terminal app-side states (downloaded, canceled, failed) cannot be rolled
    // back by late or out-of-order worker ticks, and an app-paused row must
    // not flip back to downloading while the worker unwinds.
    if (current.status.isDownloaded ||
        current.status.isCanceled ||
        current.status.isFailed) {
      return;
    }

    if (!progress.status.isDownloaded) {
      if (current.status.isPaused &&
          (progress.status.isDownloading || progress.status.isPending)) {
        return;
      }
      await ref.read(downloadProgressStateProvider.notifier).update(progress);
      if (progress.status.isPaused) {
        await settlePausedIfComplete(progress.id);
      }
      return;
    }

    await settleCompleted(progress);
  }

  Future<void> _notifyStatus({
    required String id,
    required String title,
    required NativeDownloadStatus status,
    required int progress,
    String? subtitle,
    String? filePath,
  }) async {
    try {
      await ref
          .read(nativeDownloaderProvider)
          .showNotification(
            DownloadNotificationRequest(
              id: id,
              title: title,
              status: status,
              progress: progress,
              subtitle: subtitle,
              filePath: filePath,
            ),
          );
    } catch (e) {
      mainLog.e('Downloader: failed to notify $title', e);
    }
  }

  /// Returns a local file from the media cache or the image disk cache.
  Future<File?> _getCachedFile(String url) async {
    try {
      final hit = await ref
          .read(mediaCacheProvider)
          .lookup(url)
          .timeout(const Duration(seconds: 2));
      if (hit != null && hit.existsSync()) {
        return hit;
      }
    } catch (e) {
      mainLog.e('Downloader: Failed to read media cache for $url', e);
    }
    try {
      final info = await BooruCacheManager.instance.getFileFromCache(url);
      final file = info?.file;
      if (file != null && file.existsSync()) {
        return file;
      }
    } catch (e) {
      mainLog.e('Downloader: Failed to get cached file', e);
    }
    return null;
  }

  /// Copy cached file to downloads folder
  Future<String?> _copyFromCache(
    File cachedFile,
    Post post,
    String fileName,
    String url,
    String folder,
  ) async {
    final sharedStorageHandle = ref.read(sharedStorageHandleProvider);
    if (!await sharedStorageHandle.init()) return null;

    if (folder.isNotEmpty) sharedStorageHandle.createSubDir(folder);
    final destPath = p.join(sharedStorageHandle.path, folder, fileName);
    final destFile = File(destPath);
    DownloadEntry? entry;

    try {
      var sourceFile = cachedFile;
      if (!sourceFile.existsSync()) {
        final relocated = await ref
            .read(mediaCacheProvider)
            .lookup(url)
            .timeout(const Duration(seconds: 2), onTimeout: () => null);
        if (relocated == null || !relocated.existsSync()) {
          return null;
        }
        sourceFile = relocated;
      }
      // Copy the cached file to downloads
      await sourceFile.copy(destPath);

      // Verify the file was copied
      if (!destFile.existsSync()) {
        return null;
      }

      // The disk cache keeps the body even when it cannot be decoded as an
      // image (the provider only evicts its memory entry), so the bytes are
      // checked before the row may claim success. The bad copy and its cache
      // entry are dropped so the network below is tried instead of copying
      // the same page again.
      if (!sharedStorageHandle.isValidMedia(destPath)) {
        mainLog.w('Downloader: cached file for $url is not media');
        await _deleteFile(destFile);
        await _evictCache(url);
        return null;
      }

      // Trigger media scan so it appears in gallery. A scan that fails says
      // nothing about the bytes, so the record is still written: the next boot
      // scans the finished file again.
      try {
        await StorageUtil().scanMedia(destPath);
      } catch (e) {
        mainLog.e('Downloader: failed to scan $destPath', e);
      }

      // Create a fake task ID for tracking. Microseconds: two copies started in
      // the same millisecond would share an id, and a record with an existing
      // id is replaced instead of added.
      final taskId =
          '$_cacheTaskPrefix${DateTime.now().microsecondsSinceEpoch}';

      // Show notification for cached download. The notification reports a
      // finished record, it is not a condition for having one.
      await _notifyStatus(
        id: taskId,
        title: fileName,
        status: NativeDownloadStatus.complete,
        progress: 100,
        filePath: destPath,
      );

      entry = DownloadEntry(
        id: taskId,
        post: post,
        dest: p.join(folder, fileName),
      );
      await ref.read(downloadEntryStateProvider.notifier).add(entry);

      // Mark as completed immediately
      await ref
          .read(downloadProgressStateProvider.notifier)
          .update(
            DownloadProgress(
              id: taskId,
              progress: 100,
              status: DownloadStatus.downloaded,
              timestamp: DateTime.now().millisecondsSinceEpoch,
            ),
          );

      // The cached path already holds the finished bytes, so its metadata is
      // written here instead of waiting for a plugin event that never comes.
      await writeDownloadSidecar(root: sharedStorageHandle.path, entry: entry);

      return taskId;
    } catch (e, stack) {
      // A copy or a record write can fail halfway. The file and any record
      // already published are dropped before the network path runs: keeping
      // either would leave a row whose file is unreadable, while a failed copy
      // would be resumed by a later attempt on the same name.
      mainLog.e('Downloader: failed to copy $url from the cache', e, stack);
      await _deleteFile(destFile);
      final failedEntry = entry;
      if (failedEntry != null) {
        await deleteDownloadSidecar(
          root: sharedStorageHandle.path,
          dest: failedEntry.dest,
        );
        try {
          await ref
              .read(downloadEntryStateProvider.notifier)
              .remove(failedEntry.id);
        } catch (e, stack) {
          mainLog.e('Downloader: failed to drop ${failedEntry.id}', e, stack);
        }
      }
      return null;
    }
  }

  Future<void> _deleteFile(File file) async {
    try {
      if (file.existsSync()) await file.delete();
    } catch (e) {
      mainLog.e('Downloader: failed to delete ${file.path}', e);
    }
  }

  Future<void> _evictCache(String url) async {
    try {
      await ref
          .read(mediaCacheProvider)
          .remove(url)
          .timeout(const Duration(seconds: 2), onTimeout: () {});
    } catch (e) {
      mainLog.e('Downloader: failed to evict media cache for $url', e);
    }
    try {
      await BooruCacheManager.instance.removeFile(url);
    } catch (e) {
      mainLog.e('Downloader: failed to evict the cached $url', e);
    }
  }

  Future<String?> download(
    Post post, {
    String? url,
    String Function(String fileName)? dest,
    bool preferCache = true,
    String? replacingId,
  }) async {
    // Some engines answer with an empty sample url for small images, and an
    // empty url only ever produces a task that fails right away.
    final fileUrl = url != null && url.isNotEmpty ? url : post.originalFile;
    if (fileUrl.isEmpty) return null;

    final sharedStorageHandle = ref.read(sharedStorageHandleProvider);
    if (!await sharedStorageHandle.init()) {
      mainLog.e('Downloader: download folder is not writable');
      return null;
    }

    String? fileName;
    try {
      // Resolved once so the cache copy and the queued task write the same
      // path, and so the entry reports the name the file actually got.
      final folder = _folderFor(post);
      if (folder.isNotEmpty) sharedStorageHandle.createSubDir(folder);
      fileName = claimFileName(
        fileUrl,
        folder: folder,
        replacingId: replacingId,
      );

      // Try to use cached file first if enabled
      if (preferCache) {
        final cachedFile = await _getCachedFile(fileUrl);
        if (cachedFile != null) {
          final taskId = await _copyFromCache(
            cachedFile,
            post,
            fileName,
            fileUrl,
            folder,
          );
          if (taskId != null) {
            return taskId;
          }
        }
      }

      // Fall back to network download
      return await _downloadFromNetwork(post, fileUrl, fileName, folder, dest);
    } catch (e, stack) {
      // The caller drives the UI from the result: an exception here would
      // escape its pending flag and leave the control disabled for good.
      mainLog.e('Downloader: failed to start $fileUrl', e, stack);
      return null;
    } finally {
      // The claim covers only the gap before the entry is published, and the
      // entry list is what keeps the name taken from then on.
      if (fileName != null) releaseName(fileName);
    }
  }

  /// File name for [fileUrl] that neither a queued entry, a download started
  /// moments ago nor an existing file in [folder] already claims.
  ///
  /// The native worker opens the target path in append mode, so a second
  /// download resolving to a name already on disk would resume the first one's
  /// bytes and both would end up reporting a corrupt file as complete. A
  /// leading dot is stripped as well: a name like '.nomedia' would hide the
  /// whole folder from the gallery.
  ///
  /// Entries keep names unique across folders: two servers can hold a file
  /// with the same name, but a row that only shows the base name would make
  /// the pair indistinguishable. Only the disk check looks inside [folder],
  /// since the same name in another folder is not in the way.
  ///
  /// The name is claimed here and stays claimed until [releaseName]: the batch
  /// path names its files through this as well, so two downloads started from
  /// different screens cannot settle on the same path.
  String claimFileName(
    String fileUrl, {
    String folder = '',
    String? replacingId,
  }) {
    final decoded = decodeComponentSafely(fileUrl.fileName);
    final sanitized = decoded
        .replaceAll(RegExp(r'([^a-zA-Z0-9\s\.\(\)_\-]+)'), '_')
        .replaceFirst(RegExp(r'^\.+'), '');
    final dot = sanitized.lastIndexOf('.');
    var stem = (dot > 0 ? sanitized.substring(0, dot) : sanitized).trim();
    var ext = dot > 0 ? sanitized.substring(dot) : '';
    if (ext.length > 16) {
      stem = '$stem$ext';
      ext = '';
    }
    if (stem.length > 180) {
      stem = stem.substring(0, 180).trim();
    }
    final base = stem.isEmpty ? 'image' : stem;

    final taken = ref
        .read(downloadEntryStateProvider)
        .where((it) => it.id != replacingId)
        .map((it) => p.basename(it.dest))
        .toSet();
    final sharedStorageHandle = ref.read(sharedStorageHandleProvider);
    if (folder.isNotEmpty) sharedStorageHandle.createSubDir(folder);

    bool isCandidateTaken(String candidate) {
      if (taken.contains(candidate) || _reservedNames.contains(candidate)) {
        return true;
      }
      final relative = p.join(folder, candidate);
      if (sharedStorageHandle.fileExists(relative)) {
        return true;
      }
      try {
        final f = File(p.join(sharedStorageHandle.path, relative));
        f.createSync(exclusive: true);
        f.deleteSync();
        return false;
      } on PathExistsException {
        return true;
      } on FileSystemException {
        return false;
      } catch (_) {
        return false;
      }
    }

    var candidate = '$base$ext';
    var suffix = 1;
    while (isCandidateTaken(candidate)) {
      candidate = '${base}_${suffix++}$ext';
    }
    _reservedNames.add(candidate);
    return candidate;
  }

  /// Gives a name claimed by [claimFileName] back once its entry exists or the
  /// download never started.
  void releaseName(String fileName) {
    _reservedNames.remove(fileName);
  }

  /// Folder a new file of [post] is written into.
  ///
  /// Resolved once per download: the setting may change while a transfer runs,
  /// and a queued task keeps writing to the folder it was enqueued into.
  String _folderFor(Post post) {
    return downloadFolderOf(
      post,
      servers: ref.read(serverStateProvider),
      groupByServer: ref.read(downloadSettingStateProvider).groupByServer,
    );
  }

  Future<String?> _downloadFromNetwork(
    Post post,
    String fileUrl,
    String fileName,
    String folder,
    String Function(String fileName)? dest,
  ) async {
    final sharedStorageHandle = ref.read(sharedStorageHandleProvider);
    // Enqueuing into a folder that does not exist only produces a task that
    // cannot write its file.
    if (!await sharedStorageHandle.init()) {
      mainLog.e('Downloader: download folder is not writable');
      return null;
    }
    final savedDir = folder.isEmpty
        ? sharedStorageHandle.path
        : sharedStorageHandle.createSubDir(folder).path;

    final versionRepo = ref.read(versionRepoProvider);
    // Use post URL for referer (like image viewer does), not file URL
    final refererUrl = post.postUrl.isEmpty ? fileUrl : post.postUrl;
    final mediaUri = Uri.tryParse(fileUrl);
    final clearance = mediaUri == null
        ? null
        : ref.read(webClearanceRepoProvider).forHost(mediaUri.host);

    final headers = HeadersFactory.builder()
        .setUserAgent(versionRepo.current)
        .setReferer(createReferer(refererUrl))
        .build();
    if (clearance != null) {
      headers[HttpHeaders.userAgentHeader] = clearance.userAgent;
      final merged = mergeCookieHeaders(
        headers[HttpHeaders.cookieHeader],
        clearance.cookies,
      );
      if (merged.isNotEmpty) {
        headers[HttpHeaders.cookieHeader] = merged;
      }
    }

    final nativeDownloader = ref.read(nativeDownloaderProvider);
    final taskId = await nativeDownloader.enqueue(
      EnqueueDownloadRequest(
        url: fileUrl,
        fileName: fileName,
        savedDir: savedDir,
        showNotification: true,
        openFileFromNotification: true,
        headers: headers,
      ),
    );

    if (taskId != null) {
      final entry = DownloadEntry(
        id: taskId,
        post: post,
        dest: dest?.call(fileName) ?? p.join(folder, fileName),
      );
      try {
        await ref.read(downloadEntryStateProvider.notifier).add(entry);
      } catch (e, stack) {
        // The worker is already running, but no record refers to it: its
        // completion event would be dropped and its file would land where no
        // row points. The task and whatever it already wrote are removed.
        mainLog.e('Downloader: failed to record the task $taskId', e, stack);
        try {
          await nativeDownloader.remove(taskId, true);
        } catch (e, stack) {
          mainLog.e('Downloader: failed to drop the task $taskId', e, stack);
        }
        return null;
      }

      await reconcileStartedTask(taskId);
    }
    return taskId;
  }

  /// Retries the download behind [id] and reports whether it restarted.
  ///
  /// The platform retry keeps the task id; the fallback starts a new task and
  /// moves the record, so the caller's id no longer names the download after
  /// a successful fallback.
  Future<bool> retry({required String id}) async {
    if (!_retrying.add(id)) return false;

    try {
      final entry = ref.read(downloadEntryStateProvider).getById(id);
      if (entry.id.isEmpty) return false;

      final currentProgress = ref
          .read(downloadProgressStateProvider)
          .getById(id);
      var task = _hasNativeTask(id) ? await _taskById(id) : null;
      if (task != null &&
          task.status == NativeDownloadStatus.complete &&
          !currentProgress.status.isFailed &&
          !currentProgress.status.isCanceled) {
        if (await settleCompleted(
          DownloadProgress(
            id: id,
            status: DownloadStatus.downloaded,
            progress: 100,
            timestamp: DateTime.now().millisecondsSinceEpoch,
          ),
        )) {
          return true;
        }
        task = null;
      }
      String? newId;
      if (task != null &&
          (task.status == NativeDownloadStatus.failed ||
              task.status == NativeDownloadStatus.canceled)) {
        try {
          newId = await ref.read(nativeDownloaderProvider).retry(id);
        } catch (e, stack) {
          mainLog.w('Downloader: the platform cannot retry $id', e, stack);
        }
      }
      if (newId != null) {
        final aborted =
            _abortedRekeys.remove(id) ||
            ref.read(downloadEntryStateProvider).getById(id).id.isEmpty;
        if (aborted) {
          await ref.read(nativeDownloaderProvider).remove(newId, true);
          if (!entry.post.isReserved &&
              entry.dest.isNotEmpty &&
              !_hasSibling(id, entry.dest)) {
            await _deleteLocalContent(entry.dest);
          }
          return false;
        }
        // The retried task carries a new id from here on, so nothing would ever
        // write the row of the old one again. The record moves to the new id
        // first: a death before the old rows are dropped leaves a duplicate the
        // boot reconciliation settles, while dropping them first would leave the
        // running task with nothing pointing at it.
        await ref
            .read(downloadEntryStateProvider.notifier)
            .update(id, entry.copyWith(id: newId));
        await ref.read(downloadProgressStateProvider.notifier).remove(id);

        await reconcileStartedTask(newId);
        return true;
      }

      if (_abortedRekeys.remove(id) ||
          ref.read(downloadEntryStateProvider).getById(id).id.isEmpty) {
        return false;
      }

      // The plugin only retries a FAILED or CANCELED row. A download cancelled
      // before its worker started keeps an ENQUEUED row that no Worker will ever
      // report, so the platform refuses it and the row here can never recover on
      // its own. The task is started again from the URL recorded with it, or from
      // the post when no native row survives.
      return await _reenqueue(entry, task: task);
    } finally {
      _abortedRekeys.remove(id);
      _retrying.remove(id);
    }
  }

  /// Length the server reports for the file behind [id], or null when it
  /// cannot be read.
  ///
  /// The native worker treats the end of the response stream as a finished
  /// transfer, so a connection the server drops mid-body still arrives as
  /// COMPLETE with a short file. Only the length from the server separates
  /// that from a whole download; a host that rejects the request or sends no
  /// length yields null, leaving the caller with the header check alone.
  Future<int?> expectedSizeOf(String id) async {
    if (!_hasNativeTask(id)) return null;
    final task = await _taskById(id);
    if (task == null || task.url.isEmpty) return null;
    final uri = Uri.tryParse(task.url);
    if (uri == null) return null;

    final entry = ref.read(downloadEntryStateProvider).getById(id);
    final pageUrl = entry.post.postUrl.isEmpty ? task.url : entry.post.postUrl;
    final clearance = ref.read(webClearanceRepoProvider).forHost(uri.host);
    final headers = HeadersFactory.builder()
        .setUserAgent(ref.read(versionRepoProvider).current)
        .setReferer(createReferer(pageUrl))
        .build();
    if (clearance != null) {
      headers[HttpHeaders.userAgentHeader] = clearance.userAgent;
      final merged = mergeCookieHeaders(
        headers[HttpHeaders.cookieHeader],
        clearance.cookies,
      );
      if (merged.isNotEmpty) {
        headers[HttpHeaders.cookieHeader] = merged;
      }
    }

    final client = HttpClient()
      ..autoUncompress = false
      ..connectionTimeout = _sizeProbeTimeout;
    try {
      try {
        final head = await _probeSize(client, uri, headers, head: true);
        if (head != null) return head;
      } catch (e) {
        // A host that closes the connection on HEAD still answers the range
        // request below.
        mainLog.w('Downloader: HEAD probe failed for ${task.url}', e);
      }

      // A host that denies HEAD or leaves the length out of the answer still
      // reports the whole size of a one-byte range request in `Content-Range`.
      return await _probeSize(client, uri, headers, head: false);
    } catch (e) {
      mainLog.w('Downloader: no length for ${task.url}', e);
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Length the server reports for [uri], or null when the answer carries
  /// none.
  ///
  /// The body is never read: the response is dropped together with the client
  /// in [expectedSizeOf], so a host that ignores the range cannot stream a
  /// whole file just for the probe.
  Future<int?> _probeSize(
    HttpClient client,
    Uri uri,
    Map<String, String> headers, {
    required bool head,
  }) => probeRemoteFileSize(
    client,
    uri,
    headers,
    head: head,
    timeout: _sizeProbeTimeout,
  );

  static const _sizeProbeTimeout = Duration(seconds: 5);

  /// Applies the completion checks to [progress] and records the outcome.
  ///
  /// The native worker reports any HTTP 200 body as complete, and a pause that
  /// lands after the last byte of the body leaves a finished file labelled
  /// paused, so both paths meet here: the file has to be media, its length has
  /// to match the one the server reports when one can be read, and only then
  /// is it indexed, given its sidecar and recorded as downloaded. A body the
  /// checks reject is deleted first: the worker resumes whatever file it finds
  /// at the destination, so keeping it would only feed the next attempt.
  ///
  /// Reports whether the row was settled as downloaded. A [knownSize] already
  /// read from the server skips the probe.
  Future<bool> settleCompleted(DownloadProgress progress, {int? knownSize}) {
    final existing = _settling[progress.id];
    if (existing != null) return existing;

    final future = _settleCompleted(progress, knownSize: knownSize);
    _settling[progress.id] = future;
    return future.whenComplete(() {
      if (identical(_settling[progress.id], future)) {
        _settling.remove(progress.id);
      }
    });
  }

  Future<bool> _settleCompleted(
    DownloadProgress progress, {
    int? knownSize,
  }) async {
    final progressState = ref.read(downloadProgressStateProvider.notifier);
    final entry = ref.read(downloadEntryStateProvider).getById(progress.id);
    // A task without an entry was cleared while it was still running: a row
    // for it would be one the Downloads list can never show.
    if (entry.id.isEmpty) return false;

    final storage = ref.read(sharedStorageHandleProvider);

    Future<void> reject(
      String reason, {
      File? extraFile,
      String? taskUrl,
    }) async {
      mainLog.w('Downloader: $reason, marking the download as failed');
      final currentEntry = ref
          .read(downloadEntryStateProvider)
          .getById(progress.id);
      final currentProgress = ref
          .read(downloadProgressStateProvider)
          .getById(progress.id);
      final hasSibling = _hasSibling(progress.id, entry.dest);

      if (extraFile != null) {
        await _deleteFile(extraFile);
      }
      if (!entry.post.isReserved && !hasSibling) {
        // Keeping the bytes would let the platform retry append to them: the
        // worker resumes from whatever length the destination already has.
        await _deleteLocalContent(entry.dest);
      }
      if (_hasNativeTask(progress.id)) {
        if (currentEntry.id.isNotEmpty) {
          var recordedUrl = taskUrl;
          if (recordedUrl == null || recordedUrl.isEmpty) {
            recordedUrl = (await _taskById(progress.id))?.url;
          }
          if (recordedUrl != null && recordedUrl.isNotEmpty) {
            _rejectedUrls[progress.id] = recordedUrl;
          }
        }
        try {
          await ref
              .read(nativeDownloaderProvider)
              .remove(progress.id, !hasSibling);
        } catch (e, stack) {
          mainLog.e(
            'Downloader: failed to clear rejected task ${progress.id}',
            e,
            stack,
          );
        }
      }
      if (currentEntry.id.isEmpty ||
          currentProgress.status.isCanceled ||
          currentProgress.status.isFailed) {
        return;
      }
      await progressState.update(
        DownloadProgress(
          id: progress.id,
          status: DownloadStatus.failed,
          progress: progress.progress,
          timestamp: progress.timestamp,
        ),
      );
      await _notifyStatus(
        id: progress.id,
        title: entry.dest.isNotEmpty ? p.basename(entry.dest) : progress.id,
        status: NativeDownloadStatus.failed,
        progress: progress.progress.clamp(-1, 100),
      );
    }

    // The update APK is written to the cache folder, not to the shared one,
    // and its entry resolves against the shared folder. Validating it there
    // would fail every update right after it arrived.
    if (!entry.post.isReserved) {
      if (!storage.isValidMedia(entry.dest)) {
        await reject('${entry.dest} is not media');
        return false;
      }

      // A body that ends before its last byte still looks complete to the
      // worker, so a truncated transfer only shows up when its size is
      // compared with the length the server reports. A host that reports none
      // yields no expectation and keeps the header check as the only guard.
      final expectedSize = knownSize ?? await expectedSizeOf(progress.id);
      final actualSize = storage.fileSize(entry.dest);
      if (expectedSize != null &&
          actualSize != null &&
          actualSize != expectedSize) {
        await reject(
          '${entry.dest} has $actualSize bytes, the server reports $expectedSize',
        );
        return false;
      }

      try {
        await storage.rescanFile(entry.dest);
      } catch (e) {
        mainLog.e('Downloader: failed to scan ${entry.dest}', e);
      }
    } else {
      final task = await _taskById(progress.id);
      if (task == null) {
        await reject('APK task ${progress.id} is missing');
        return false;
      }
      final apkFile = File(p.join(task.savedDir, entry.dest));
      if (!isValidApkFile(apkFile)) {
        await reject(
          'APK at ${apkFile.path} is invalid or incomplete',
          extraFile: apkFile,
          taskUrl: task.url,
        );
        return false;
      }
      final expectedSize = knownSize ?? await expectedSizeOf(progress.id);
      final actualSize = apkFile.existsSync() ? apkFile.lengthSync() : null;
      if (expectedSize != null &&
          actualSize != null &&
          actualSize != expectedSize) {
        await reject(
          '${entry.dest} has $actualSize bytes, the server reports $expectedSize',
          extraFile: apkFile,
          taskUrl: task.url,
        );
        return false;
      }
    }

    // The row can be deleted, canceled, or cleared while the size probe
    // and the scan above are on the wire. Finishing then would write metadata
    // for a file that is gone and a status no entry names.
    final latestProgress = ref
        .read(downloadProgressStateProvider)
        .getById(progress.id);
    if (latestProgress.status.isCanceled || latestProgress.status.isFailed) {
      return false;
    }

    final recorded = ref.read(downloadEntryStateProvider);
    if (recorded.getById(progress.id).id.isEmpty) return false;

    // The finished file now has a record that survives the entry list:
    // deleting the record does not delete the file, so the metadata is what
    // still ties a file on disk to the post it came from. App-owned rows are
    // skipped inside the helper.
    await writeDownloadSidecar(root: storage.path, entry: entry);

    // Re-check after the sidecar write: a concurrent cancel or clear during
    // that write must neither leave an orphan sidecar for a deleted file nor
    // publish downloaded over a canceled or removed row.
    final postSidecarProgress = ref
        .read(downloadProgressStateProvider)
        .getById(progress.id);
    final postSidecarEntry = ref
        .read(downloadEntryStateProvider)
        .getById(progress.id);
    if (postSidecarProgress.status.isCanceled ||
        postSidecarProgress.status.isFailed ||
        postSidecarEntry.id.isEmpty) {
      if (!entry.post.isReserved &&
          !_hasSibling(progress.id, entry.dest) &&
          !storage.fileExists(entry.dest)) {
        await deleteDownloadSidecar(root: storage.path, dest: entry.dest);
      }
      return false;
    }

    await progressState.update(progress);
    return true;
  }

  /// Settles a paused row whose file already reached its full length.
  ///
  /// Pausing after the worker read the last byte of the body leaves the row
  /// paused while the file is complete. Every resume would then send
  /// `Range: bytes=<length>-`, which a server answers with 416, and the
  /// platform retry repeats the same request: the row could never finish.
  ///
  /// The worker's progress alone cannot separate a finished transfer from a
  /// stopped one: a body that arrives without a declared length reports a
  /// progress above 100 after its first chunk. Only a length read back from
  /// the server settles the row, so a host that reports none, and a file that
  /// stopped short of it, both keep their paused row.
  Future<void> settlePausedIfComplete(String id) async {
    final progress = ref.read(downloadProgressStateProvider).getById(id);
    if (!progress.status.isPaused || progress.progress < 100) return;

    final entry = ref.read(downloadEntryStateProvider).getById(id);
    if (entry.id.isEmpty) return;

    final expectedSize = await expectedSizeOf(id);
    if (expectedSize == null) return;

    final currentProgress = ref.read(downloadProgressStateProvider).getById(id);
    if (!currentProgress.status.isPaused) return;

    final currentEntry = ref.read(downloadEntryStateProvider).getById(id);
    if (currentEntry.id.isEmpty) return;

    final storage = ref.read(sharedStorageHandleProvider);
    if (storage.fileSize(currentEntry.dest) != expectedSize) return;

    await settleCompleted(
      DownloadProgress(
        id: id,
        status: DownloadStatus.downloaded,
        progress: 100,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      ),
      knownSize: expectedSize,
    );
  }

  /// Settles rows whose terminal event was sent before the app listened.
  ///
  /// The plugin keeps its task rows across a restart, but an event that lands
  /// between the boot reconciliation and the root listener is delivered to a
  /// port nothing listens to yet, leaving the row on its last in-flight
  /// status. Reading the rows once after the listener is attached gives those
  /// terminal states a second chance; a row the app already settled is not
  /// touched, so its own answer stands.
  Future<void> catchUp() async {
    bool unsettled(DownloadProgress progress) =>
        progress.status.isPending ||
        progress.status.isDownloading ||
        progress.status.isPaused ||
        progress.status.isEmpty;
    final ids = ref
        .read(downloadProgressStateProvider)
        .where(unsettled)
        .map((p) => p.id)
        .where(_hasNativeTask)
        .toList();
    if (ids.isEmpty) return;
    final List<NativeDownloadTask> tasks;
    try {
      tasks = await ref.read(nativeDownloaderProvider).loadTasksById(ids);
    } catch (e, stack) {
      mainLog.e(
        'Downloads: failed to read the tasks for the catch-up',
        e,
        stack,
      );
      return;
    }

    for (final task in tasks) {
      // The entry may have settled while the native snapshot was in flight.
      final progress = ref.read(downloadProgressByIdProvider)[task.taskId];
      if (progress == null || !unsettled(progress)) continue;

      final status = downloadStatusOf(task.status);
      if (status.isDownloaded) {
        await settleCompleted(
          DownloadProgress(
            id: task.taskId,
            status: DownloadStatus.downloaded,
            progress: task.progress.clamp(0, 100).toInt(),
            timestamp: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        continue;
      }

      // The states a worker leaves behind when it stops. A paused row keeps
      // its file unless the file turns out to be complete, in which case the
      // row is settled here instead of waiting for a resume that cannot
      // advance it.
      if (!status.isFailed && !status.isCanceled && !status.isPaused) continue;

      await ref
          .read(downloadProgressStateProvider.notifier)
          .update(
            DownloadProgress(
              id: task.taskId,
              status: status,
              progress: task.progress.clamp(0, 100).toInt(),
              timestamp: DateTime.now().millisecondsSinceEpoch,
            ),
          );
      if (status.isPaused) await settlePausedIfComplete(task.taskId);
    }
  }

  /// Retries every failed entry that is not a reserved updater task.
  ///
  /// One at a time: a burst of retries would open as many requests at once
  /// and let several name claims race for the same path. A row that cannot be
  /// retried is skipped without stopping the rest, and the count returned is
  /// the number of entries that really restarted.
  Future<int> retryAllFailed() async {
    final statuses = ref.read(downloadStatusesProvider);
    final entries = ref
        .read(downloadEntryStateProvider)
        .whereNotReserved()
        .where((entry) => statuses[entry.id]?.isFailed ?? false)
        .toList();

    var retried = 0;
    for (final entry in entries) {
      try {
        if (ref.read(downloadStatusesProvider)[entry.id] !=
            DownloadStatus.failed) {
          continue;
        }
        if (await retry(id: entry.id)) retried++;
      } catch (e, stack) {
        mainLog.e('Downloader: failed to retry ${entry.id}', e, stack);
      }
    }
    return retried;
  }

  /// Pauses the native task behind [id], keeping its partial file.
  ///
  /// Cache and batch rows have no native task. The pause call reports nothing,
  /// so the task is read back afterwards: a worker that finished or failed in
  /// the meantime reports that state instead of being relabelled paused.
  Future<void> pause({required String id}) async {
    if (!_hasNativeTask(id)) return;

    final progress = ref.read(downloadProgressStateProvider).getById(id);
    // Only a running download can be paused; a finished row would only be
    // downgraded, and an enqueued task that no worker has picked up cannot
    // report the paused state the row would need to offer a resume.
    if (!progress.status.isDownloading) return;

    try {
      await ref.read(nativeDownloaderProvider).pause(id);
    } catch (e, stack) {
      mainLog.e('Downloader: failed to pause $id', e, stack);
    }

    final latest = ref.read(downloadProgressStateProvider).getById(id);
    if (latest.status.isDownloaded ||
        latest.status.isFailed ||
        latest.status.isCanceled) {
      return;
    }

    final task = await _taskById(id);
    final afterLookup = ref.read(downloadProgressStateProvider).getById(id);
    if (afterLookup.status.isDownloaded ||
        afterLookup.status.isFailed ||
        afterLookup.status.isCanceled) {
      return;
    }
    if (ref.read(downloadEntryStateProvider).getById(id).id.isEmpty) return;

    if (task != null && task.status != NativeDownloadStatus.undefined) {
      final status = downloadStatusOf(task.status);
      if (status.isDownloaded) {
        await settleCompleted(
          DownloadProgress(
            id: id,
            status: DownloadStatus.downloaded,
            progress: 100,
            timestamp: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        return;
      }
      // If the task in SQLite is still running, the native pause has signaled
      // cancellation but the worker has not exited inputStream.read yet. Do
      // not overwrite the paused status with downloading.
      final effectiveStatus = status.isDownloading
          ? DownloadStatus.paused
          : status;
      await ref
          .read(downloadProgressStateProvider.notifier)
          .update(
            DownloadProgress(
              id: id,
              status: effectiveStatus,
              progress: task.progress.clamp(0, 100).toInt(),
              timestamp: DateTime.now().millisecondsSinceEpoch,
            ),
          );
      // A pause that landed after the worker read the last body byte leaves a
      // complete file labelled paused, and no resume can advance it: the
      // resume starts at the end of the file.
      if (effectiveStatus.isPaused) await settlePausedIfComplete(id);
      return;
    }

    // The row is gone from the queue but the download did not report a
    // terminal state: keep the last progress and let the boot reconciliation
    // settle a task that really disappeared.
    await ref
        .read(downloadProgressStateProvider.notifier)
        .update(
          DownloadProgress(
            id: id,
            status: DownloadStatus.paused,
            progress: afterLookup.progress,
            timestamp: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    await settlePausedIfComplete(id);
  }

  /// Resumes the native task behind [id].
  ///
  /// The plugin restarts a paused task under a new id, so the entry and its
  /// progress move to that id exactly like [retry]: the replacement record is
  /// written before the old one goes, and a death in between leaves a
  /// duplicate the boot reconciliation settles.
  Future<void> resume({required String id}) async {
    if (!_hasNativeTask(id)) return;
    if (!_resuming.add(id)) return;

    try {
      final progress = ref.read(downloadProgressStateProvider).getById(id);
      if (!progress.status.isPaused) return;

      final entry = ref.read(downloadEntryStateProvider).getById(id);
      if (entry.id.isEmpty) return;

      String? newId;
      try {
        newId = await ref.read(nativeDownloaderProvider).resume(id);
      } catch (e, stack) {
        mainLog.e('Downloader: failed to resume $id', e, stack);
      }

      final aborted =
          _abortedRekeys.remove(id) ||
          ref.read(downloadEntryStateProvider).getById(id).id.isEmpty ||
          ref.read(downloadProgressStateProvider).getById(id).status.isCanceled;
      if (aborted) {
        if (newId != null) {
          await ref.read(nativeDownloaderProvider).remove(newId, true);
        }
        if (!entry.post.isReserved &&
            entry.dest.isNotEmpty &&
            !_hasSibling(id, entry.dest)) {
          await _deleteLocalContent(entry.dest);
        }
        return;
      }

      if (newId == null) {
        // If the task is still running in the background worker while pausing,
        // wait rather than re-enqueuing and destroying partial bytes.
        final currentTask = await _taskById(id);
        if (currentTask != null &&
            currentTask.status == NativeDownloadStatus.running) {
          mainLog.w(
            'Downloader: task $id is still stopping, skipping re-enqueue',
          );
          return;
        }
        await _reenqueue(entry);
        return;
      }

      if (newId != id) {
        await ref
            .read(downloadEntryStateProvider.notifier)
            .update(id, entry.copyWith(id: newId));
        await ref.read(downloadProgressStateProvider.notifier).remove(id);
      }

      await reconcileStartedTask(newId, defaultProgress: progress.progress);
    } finally {
      _abortedRekeys.remove(id);
      _resuming.remove(id);
    }
  }

  /// Starts the download behind [entry] again from scratch.
  ///
  /// The URL it was asked for is read from the native task row before that row
  /// is dropped; the refused row would otherwise be read back as live by the
  /// boot reconciliation. A record without such a row, such as one restored
  /// from a backup, falls back to the URLs kept with its post.
  ///
  /// Reports whether a replacement download was started. A false leaves the
  /// old record in place, so the user still has something to retry from.
  Future<bool> _reenqueue(
    DownloadEntry entry, {
    NativeDownloadTask? task,
  }) async {
    if (entry.post.isReserved) return false;

    task ??= _hasNativeTask(entry.id) ? await _taskById(entry.id) : null;
    final rejectedUrl = _rejectedUrls[entry.id];
    final url = task != null && task.url.isNotEmpty
        ? task.url
        : (rejectedUrl != null && rejectedUrl.isNotEmpty
              ? rejectedUrl
              : _postFileUrl(entry.post));
    if (url.isEmpty) {
      mainLog.w('Downloader: no URL left to restart ${entry.id}');
      return false;
    }

    if (task != null) {
      await ref.read(nativeDownloaderProvider).remove(entry.id, false);
    }
    // Whatever the failed attempt left is either partial or not media at all,
    // unless another live entry already points to the same destination.
    final hasSibling = ref
        .read(downloadEntryStateProvider)
        .any((it) => it.id != entry.id && it.dest == entry.dest);
    if (!hasSibling) {
      await _deleteLocalContent(entry.dest);
    }

    final newId = await download(
      entry.post,
      url: url,
      preferCache: false,
      replacingId: entry.id,
    );
    if (newId == null) {
      mainLog.w('Downloader: failed to restart ${entry.id}');
      return false;
    }

    _rejectedUrls.remove(entry.id);
    // The replacement record is in place; the old one goes last so a failed
    // start above left the user something to retry from.
    await ref.read(downloadEntryStateProvider.notifier).remove(entry.id);
    return true;
  }

  /// Best URL a record still carries for itself.
  ///
  /// The original is what a download normally asks for; the smaller variants
  /// only cover a post whose original URL is empty.
  String _postFileUrl(Post post) {
    if (post.originalFile.isNotEmpty) return post.originalFile;
    if (post.sampleFile.isNotEmpty) return post.sampleFile;
    return post.previewFile;
  }

  Future<NativeDownloadTask?> _taskById(String id) async {
    try {
      return await ref.read(nativeDownloaderProvider).loadTask(id);
    } catch (e, stack) {
      mainLog.e('Downloader: failed to read the task $id', e, stack);
    }
    return null;
  }

  Future<void> cancel({required String id}) async {
    // Only a native task can be stopped; a cache or batch row has nothing the
    // plugin knows about, and the channel rejects the unknown id.
    if (!_hasNativeTask(id)) return;

    // Cancelling a finished task would downgrade its row: the native side
    // rejects retrying a completed task, so the entry could never recover.
    final initialProgress = ref.read(downloadProgressStateProvider).getById(id);
    if (initialProgress.status.isDownloaded) {
      return;
    }
    final wasPausedInApp = initialProgress.status.isPaused;

    final task = await _taskById(id);
    if (task != null && task.status == NativeDownloadStatus.complete) {
      return;
    }

    final rekeying = _resuming.contains(id) || _retrying.contains(id);
    if (rekeying) {
      _abortedRekeys.add(id);
    }

    // The task row is left in place: retry() re-enqueues from it, and boot
    // reconciliation reads a canceled row back as canceled.
    await ref.read(nativeDownloaderProvider).cancel(id);

    // The task may have completed while the channel call was in flight.
    final progress = ref.read(downloadProgressStateProvider).getById(id);
    if (progress.status.isDownloaded) return;

    final wasPaused =
        wasPausedInApp ||
        progress.status.isPaused ||
        (task != null && task.status == NativeDownloadStatus.paused);

    // Publish canceled before deleting local content so any concurrent
    // settlement pass sees the cancellation and cannot overwrite it or leave an
    // orphan sidecar behind.
    await ref
        .read(downloadProgressStateProvider.notifier)
        .update(
          DownloadProgress(
            id: id,
            status: DownloadStatus.canceled,
            progress: progress.progress,
            timestamp: DateTime.now().millisecondsSinceEpoch,
          ),
        );

    if (wasPaused && !rekeying) {
      final entry = ref.read(downloadEntryStateProvider).getById(id);
      if (!entry.post.isReserved &&
          entry.dest.isNotEmpty &&
          !_hasSibling(id, entry.dest)) {
        await _deleteLocalContent(entry.dest);
      }
    }
  }

  /// Drops the record of [id], keeping completed files on disk while removing
  /// unfinished partial content of paused entries.
  Future<void> clear({required String id}) async {
    final entry = ref.read(downloadEntryStateProvider).getById(id);
    final status = ref.read(downloadProgressStateProvider).getById(id).status;
    // Removing the native row of a running download pulls it out from under
    // the worker, which then fails on the missing row and reports an event no
    // entry names. Cancel first: the row turns terminal, and this action is
    // offered again.
    if (status.isDownloading || status.isPending) return;

    final rekeying = _resuming.contains(id) || _retrying.contains(id);
    if (rekeying) {
      _abortedRekeys.add(id);
    }

    _discardEarlyEvent(id);
    final deletePartial =
        status.isPaused &&
        !entry.post.isReserved &&
        entry.dest.isNotEmpty &&
        !_hasSibling(id, entry.dest);

    if (_hasNativeTask(id) && !rekeying) {
      // Also drops the native task row, which would otherwise be read back as
      // a pending download at the next boot.
      await ref.read(nativeDownloaderProvider).remove(id, deletePartial);
    }
    if (deletePartial && !rekeying) {
      await _deleteLocalContent(entry.dest);
    }
    _rejectedUrls.remove(id);
    await ref.read(downloadEntryStateProvider.notifier).remove(id);
  }

  bool _hasSibling(String id, String dest) {
    if (dest.isEmpty) return false;
    return ref
        .read(downloadEntryStateProvider)
        .any((it) => it.id != id && it.dest == dest);
  }

  /// Deletes the file behind [entry], keeping its record so the row can still
  /// offer a redownload.
  Future<void> deleteContent(DownloadEntry entry) async {
    _discardEarlyEvent(entry.id);
    _rejectedUrls.remove(entry.id);
    // Cache and batch rows were never in the plugin, so only the file is left
    // to remove.
    if (!_hasNativeTask(entry.id)) {
      await _deleteLocalContent(entry.dest);
      return;
    }

    try {
      await ref.read(nativeDownloaderProvider).remove(entry.id, true);
    } catch (e, stack) {
      mainLog.e('Downloader: failed to remove task', e, stack);
    }

    // The plugin only deletes the file of a task it still tracks, and the boot
    // reconciliation prunes tasks whose file never landed: a leftover file is
    // removed by its path instead.
    await _deleteLocalContent(entry.dest);

    final latest = ref.read(downloadProgressStateProvider).getById(entry.id);
    if (latest.status.isPending ||
        latest.status.isDownloading ||
        latest.status.isPaused) {
      await ref
          .read(downloadProgressStateProvider.notifier)
          .update(
            DownloadProgress(
              id: entry.id,
              status: DownloadStatus.canceled,
              progress: latest.progress,
              timestamp: DateTime.now().millisecondsSinceEpoch,
            ),
          );
    }
  }

  Future<void> _deleteLocalContent(String dest) async {
    if (dest.isEmpty) return;

    final sharedStorageHandle = ref.read(sharedStorageHandleProvider);
    if (sharedStorageHandle.fileExists(dest)) {
      try {
        final file = File(p.join(sharedStorageHandle.path, dest));
        await file.delete();
        // The bytes are gone but the gallery keeps its row for the path, which
        // turns into a thumbnail that cannot be opened: scanning the removed
        // path is what drops it.
        await sharedStorageHandle.rescanFile(dest);
      } catch (e) {
        mainLog.e('Downloader: failed to delete $dest', e);
      }
    }

    // The metadata now describes a file that is no longer there.
    await deleteDownloadSidecar(root: sharedStorageHandle.path, dest: dest);

    // The plugin deletes the file itself while it still tracks the task, so
    // the branch above never sees it. Bumping here keeps the row from showing
    // a file that is already gone.
    ref.read(downloadFileRevisionProvider.notifier).bump();
  }

  void openFile({required String id}) {
    final entry = ref.read(downloadEntryStateProvider).getById(id);
    ref.read(sharedStorageHandleProvider).open(entry.dest);
  }
}

bool _isMarkupContentType(String? type) {
  if (type == null || type.isEmpty) return false;
  return type.startsWith('text/') ||
      type == 'application/json' ||
      type == 'application/xml' ||
      type == 'application/xhtml+xml';
}

/// Probes the byte length of [uri] via HEAD or a 1-byte Range GET.
///
/// The full probe (connection setup and header read) is bounded by [timeout],
/// and markup or compressed `200 OK` answers yield `null` so soft error pages
/// or compressed wire sizes never reject a valid file on disk.
@visibleForTesting
Future<int?> probeRemoteFileSize(
  HttpClient client,
  Uri uri,
  Map<String, String> headers, {
  required bool head,
  Duration timeout = const Duration(seconds: 5),
}) {
  Future<int?> run() async {
    final request = head ? await client.headUrl(uri) : await client.getUrl(uri);
    request.followRedirects = true;
    // The worker fetches media anonymously; the probe keeps the same request
    // and only adds the headers hotlink protection checks while preserving any
    // jar cookies attached by the client overrides.
    headers.forEach((name, value) {
      if (name.toLowerCase() == HttpHeaders.cookieHeader) {
        final existing = request.headers[HttpHeaders.cookieHeader]?.join('; ');
        final merged = mergeCookieHeaders(existing, value);
        if (merged.isNotEmpty) {
          request.headers.set(HttpHeaders.cookieHeader, merged);
        }
      } else {
        request.headers.set(name, value);
      }
    });
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    if (!head) {
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
    }

    final response = await request.close();
    final contentType = response
        .headers[HttpHeaders.contentTypeHeader]
        ?.firstOrNull
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (_isMarkupContentType(contentType)) return null;

    if (response.statusCode == HttpStatus.ok) {
      final encoding = response.headers[HttpHeaders.contentEncodingHeader]
          ?.join(',')
          .trim()
          .toLowerCase();
      if (encoding != null && encoding.isNotEmpty && encoding != 'identity') {
        return null;
      }
      final length = response.contentLength;
      return length > 0 ? length : null;
    }
    if (!head && response.statusCode == HttpStatus.partialContent) {
      final range =
          response.headers[HttpHeaders.contentRangeHeader]?.firstOrNull;
      if (range == null) return null;
      final slash = range.lastIndexOf('/');
      if (slash < 0) return null;
      final total = int.tryParse(range.substring(slash + 1).trim());
      return total != null && total > 0 ? total : null;
    }
    return null;
  }

  return run().timeout(timeout);
}
