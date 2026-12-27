import 'dart:io';
import 'dart:isolate';

import 'package:boorusphere/data/repository/downloads/download_sidecar.dart';
import 'package:boorusphere/pigeon/storage_util.pi.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:boorusphere/utils/media_file.dart';
import 'package:boorusphere/utils/serial_queue.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'shared_storage_handle.g.dart';

@Riverpod(keepAlive: true)
SharedStorageHandle sharedStorageHandle(Ref ref) {
  throw UnimplementedError();
}

Future<SharedStorageHandle> provideSharedStorageHandle() async {
  final downloadPath = await StorageUtil().getDownloadPath();
  final handle = SharedStorageHandle(downloadPath: downloadPath);
  await handle.readIsHidden();
  try {
    await sanitizeDownloadSidecars(handle.path);
  } on Object catch (e) {
    mainLog.w('Downloads: failed to sanitize metadata folder', e);
  }
  return handle;
}

class SharedStorageHandle {
  SharedStorageHandle({
    required this.downloadPath,
    this.requestStoragePermission,
  });

  final String downloadPath;
  final Future<void> Function()? requestStoragePermission;

  Future<void>? _permissionRequest;
  bool? _cachedIsHidden;

  /// Keeps the marker toggles in the order the screen asked for them.
  final _queue = SerialQueue();

  String get path {
    return p.join(downloadPath, 'Boorusphere');
  }

  File get _nomedia {
    return File(p.join(path, '.nomedia'));
  }

  bool? get cachedIsHidden => _cachedIsHidden;

  bool get isHidden {
    final hidden = _nomedia.existsSync();
    _cachedIsHidden = hidden;
    return hidden;
  }

  Future<bool> readIsHidden() async {
    try {
      final hidden = await _readFileExists(_nomedia.path);
      _cachedIsHidden = hidden;
      return hidden;
    } on Object catch (e) {
      mainLog.w('SharedStorageHandle: Failed to check .nomedia', e);
      return _cachedIsHidden ?? false;
    }
  }

  /// Makes sure the shared folder exists and reports whether it is usable.
  ///
  /// [Permission.storage] maps to `READ/WRITE_EXTERNAL_STORAGE`, which the
  /// manifest caps at API 32/29, so the request cannot be granted on newer
  /// Android releases. It is still asked for where it applies, and only once
  /// per session: [init] runs twice on a cache miss while the answer cannot
  /// change in between. The folder check below is what decides, since a denied
  /// permission does not by itself mean the path is unwritable.
  Future<bool> init() async {
    final request = _permissionRequest ??= _requestPermission();
    try {
      await request;
    } catch (e) {
      if (identical(_permissionRequest, request)) {
        _permissionRequest = null;
      }
      mainLog.w('SharedStorageHandle: storage permission request failed', e);
    }
    final dir = Directory(path);
    if (!dir.existsSync()) {
      try {
        dir.createSync(recursive: true);
      } catch (e) {
        mainLog.e('SharedStorageHandle: Failed to create dir', e);
      }
    }
    return dir.existsSync();
  }

  Future<void> _requestPermission() async {
    final override = requestStoragePermission;
    if (override != null) {
      await override();
      return;
    }
    final status = await Permission.storage.request();
    if (!status.isGranted) {
      mainLog.w('SharedStorageHandle: storage permission not granted');
    }
  }

  Directory createSubDir(String directory) {
    final dir = Directory(p.join(path, directory));
    try {
      // Recursive so a folder can be nested under the shared one and so a
      // concurrent caller that created it first is not an error.
      dir.createSync(recursive: true);
    } catch (e) {
      mainLog.e('SharedStorageHandle: Failed to create subdir $directory', e);
    }
    return dir;
  }

  Future<bool> readFileExists(String relativePath) async {
    try {
      // Visible rows can hit slow shared storage while the list is scrolling.
      // ignore: avoid_slow_async_io
      return await _resolveFile(relativePath).exists();
    } on Object catch (e) {
      mainLog.w('SharedStorageHandle: Failed to check file', e);
      return false;
    }
  }

  bool fileExists(String relativePath) {
    try {
      final file = File(p.join(path, relativePath));
      return file.existsSync();
    } catch (e) {
      mainLog.e('SharedStorageHandle: Failed to check file $relativePath', e);
      return false;
    }
  }

  /// Length in bytes of the file at [dest], or null when it cannot be read.
  ///
  /// [dest] is resolved like [isValidMedia] resolves it. The size is what a
  /// length reported by the server is compared against, so a file that is
  /// about to be read has to exist: a missing one is reported as unknown
  /// instead of zero.
  int? fileSize(String dest) {
    try {
      final file = _resolveFile(dest);
      return file.existsSync() ? file.lengthSync() : null;
    } catch (e) {
      mainLog.e('SharedStorageHandle: Failed to read the size of $dest', e);
      return null;
    }
  }

  /// Whether [dest] points at a non-empty file whose head matches a media
  /// container this app writes.
  ///
  /// [dest] is resolved like [fileExists] resolves it, while an absolute path
  /// is taken as-is so the temporary folder of an archived batch can be
  /// checked as well. The check stays lenient on purpose: bytes of a known
  /// container pass whatever the extension says, and an extension that is not
  /// a media one passes unless the head is plainly markup. What it rejects is
  /// the empty file and the HTML page a hotlink-protected booru sends in place
  /// of the image.
  bool isValidMedia(String dest) {
    try {
      return isMediaFile(_resolveFile(dest));
    } catch (e) {
      mainLog.e('SharedStorageHandle: Failed to validate $dest', e);
      return false;
    }
  }

  /// Asks the platform to scan the download folder.
  ///
  /// The scanner takes files, so this only refreshes the folder entry itself:
  /// a file that has to show up in the gallery goes through [rescanFile].
  Future<void> rescan() async {
    await StorageUtil().scanMedia(path);
  }

  /// Indexes the file at [dest] into the platform media database.
  ///
  /// A file written into the folder stays out of the gallery and the media
  /// pickers until the system scans it by path.
  Future<void> rescanFile(String dest) async {
    await StorageUtil().scanMedia(_resolveFile(dest).path);
  }

  /// Toggles the marker that keeps the folder out of the gallery.
  ///
  /// The write itself is queued, not the whole run: [init] waits on a permission
  /// and [rescan] on the platform, and neither decides what the marker ends up
  /// as. What used to happen is a check-then-act split by those gaps — two flips
  /// of the switch both read the same answer, and the folder stayed marked the
  /// way the *first* one wanted.
  Future<void> hide(bool hide) async {
    await init();
    await writeNomedia(hide);
    await rescan();
  }

  /// Creates or removes the marker, exactly as [hide] asked.
  ///
  /// Queued, so a caller that arrives while the marker is still half-changed
  /// finishes the change instead of undoing it, and the last request is the one
  /// that stands. The file is written from the requested value rather than from
  /// a snapshot taken before the awaits. Only ever reached through here; it is
  /// public so a test can overlap two toggles without a device, because the
  /// permission and the media scan around it are not what is being pinned.
  Future<void> writeNomedia(bool hide) => _queue.run(() => _nomediaWrite(hide));

  Future<void> _nomediaWrite(bool hide) async {
    try {
      await _writeNomediaFile(_nomedia.path, hide);
      _cachedIsHidden = hide;
    } on Object catch (e) {
      mainLog.e('SharedStorageHandle: Failed to toggle .nomedia', e);
    }
  }

  Future<void> open(String dest, {String? on}) async {
    try {
      final filePath = p.join(on ?? path, dest);
      await StorageUtil().open(filePath);
    } catch (e) {
      mainLog.e('SharedStorageHandle: Failed to open $dest', e);
    }
  }

  File _resolveFile(String dest) {
    if (p.isAbsolute(dest)) return File(dest);
    return File(p.join(path, dest));
  }
}

Future<bool> _readFileExists(String path) =>
    Isolate.run(() => _fileExistsSync(path));

bool _fileExistsSync(String path) => File(path).existsSync();

Future<void> _writeNomediaFile(String path, bool hide) =>
    Isolate.run(() => _writeNomediaSync(path, hide));

void _writeNomediaSync(String path, bool hide) {
  final file = File(path);
  if (hide) {
    if (!file.existsSync()) file.createSync();
  } else {
    if (file.existsSync()) file.deleteSync();
  }
}
