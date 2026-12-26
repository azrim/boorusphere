import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_entry.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_progress.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/data/repository/web_clearance/web_clearance_repo.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/downloads_repo.dart';
import 'package:boorusphere/domain/repository/settings_repo.dart';
import 'package:boorusphere/domain/repository/version_repo.dart';
import 'package:boorusphere/pigeon/native_downloader.pi.dart';
import 'package:boorusphere/pigeon/storage_util.pi.dart';
import 'package:boorusphere/presentation/provider/data_backup/data_backup.dart';
import 'package:boorusphere/presentation/provider/download/download_state.dart';
import 'package:boorusphere/presentation/provider/download/downloader.dart';
import 'package:boorusphere/presentation/provider/download/downloader_handle.dart';
import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path/path.dart' as p;

class _MemoryDownloadsRepo implements DownloadsRepo {
  final Map<String, DownloadEntry> entries = {};
  final Map<String, DownloadProgress> progresses = {};

  @override
  Future<void> addEntry(DownloadEntry entry) async {
    entries[entry.id] = entry;
  }

  @override
  Future<void> removeEntry(String id) async {
    entries.remove(id);
  }

  @override
  Future<void> updateProgress(DownloadProgress progress) async {
    progresses[progress.id] = progress;
  }

  @override
  Future<void> removeProgress(String id) async {
    progresses.remove(id);
  }

  @override
  Future<Set<String>> clearEntries() async {
    entries.clear();
    return const {};
  }

  @override
  Future<void> clearProgresses() async {
    progresses.clear();
  }

  @override
  Iterable<DownloadEntry> getEntries() => entries.values;

  @override
  Iterable<DownloadProgress> getProgresses() => progresses.values;

  @override
  Future<BackupItem> export() => throw UnimplementedError();

  @override
  Future<int?> import(String src) => throw UnimplementedError();
}

class _FakeSettingsRepo implements SettingsRepo {
  final Map<Setting, Object> values = {};

  @override
  bool get isPersistent => true;

  @override
  T get<T>(Setting key, {required T or}) => (values[key] as T?) ?? or;

  @override
  Future<void> put<T>(Setting key, T value) async {
    values[key] = value as Object;
  }

  @override
  Future<int?> import(String src) => throw UnimplementedError();

  @override
  Future<BackupItem> export() => throw UnimplementedError();
}

class _FakeVersionRepo implements VersionRepo {
  @override
  AppVersion get current => const AppVersion(major: 3, minor: 2, patch: 0);

  @override
  Future<AppVersion> fetch() async => current;
}

class _FakeNativeDownloader extends NativeDownloader {
  final Map<String, NativeDownloadTask> tasks = {};
  final requestedBatches = <List<String>>[];
  final List<({String taskId, bool shouldDeleteContent})> removed = [];
  final List<EnqueueDownloadRequest> enqueued = [];
  final List<DownloadNotificationRequest> notifications = [];
  Future<void> Function(String taskId)? onPause;
  Future<void> Function(String taskId, EnqueueDownloadRequest request)?
  onEnqueue;
  Future<String?> Function(String taskId)? onResume;
  Future<String?> Function(String taskId)? onRetry;
  int _nextId = 1;

  void seedTask({
    required String id,
    required NativeDownloadStatus status,
    required String url,
    required String fileName,
    required String savedDir,
    int progress = 0,
  }) {
    tasks[id] = NativeDownloadTask(
      taskId: id,
      status: status,
      progress: progress,
      url: url,
      fileName: fileName,
      savedDir: savedDir,
      timeCreated: 1000,
    );
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> enqueue(EnqueueDownloadRequest request) async {
    final id = 'task-${_nextId++}';
    enqueued.add(request);
    tasks[id] = NativeDownloadTask(
      taskId: id,
      status: NativeDownloadStatus.enqueued,
      progress: 0,
      url: request.url,
      fileName: request.fileName,
      savedDir: request.savedDir,
      timeCreated: 2000,
    );
    final hook = onEnqueue;
    if (hook != null) {
      await hook(id, request);
    }
    return id;
  }

  @override
  Future<List<NativeDownloadTask>> loadTasks() async => tasks.values.toList();

  @override
  Future<NativeDownloadTask?> loadTask(String taskId) async => tasks[taskId];

  @override
  Future<List<NativeDownloadTask>> loadTasksById(List<String> taskIds) async {
    requestedBatches.add(taskIds);
    return taskIds
        .map((id) => tasks[id])
        .whereType<NativeDownloadTask>()
        .toList();
  }

  @override
  Future<List<NativeDownloadTask>> loadApkTasks() async => tasks.values
      .where((it) => (it.fileName ?? '').toLowerCase().endsWith('.apk'))
      .toList();

  @override
  Future<void> remove(String taskId, bool shouldDeleteContent) async {
    removed.add((taskId: taskId, shouldDeleteContent: shouldDeleteContent));
    final task = tasks.remove(taskId);
    if (shouldDeleteContent && task != null) {
      final file = File(p.join(task.savedDir, task.fileName ?? ''));
      if (file.existsSync()) file.deleteSync();
    }
  }

  @override
  Future<void> pause(String taskId) async {
    final hook = onPause;
    if (hook != null) {
      await hook(taskId);
    }
  }

  @override
  Future<String?> resume(String taskId) async {
    final hook = onResume;
    if (hook != null) {
      return hook(taskId);
    }
    return null;
  }

  @override
  Future<String?> retry(String taskId) async {
    final hook = onRetry;
    if (hook != null) {
      return hook(taskId);
    }
    final task = tasks[taskId];
    if (task == null) {
      throw PlatformException(code: 'invalid_task_id');
    }
    if (task.status != NativeDownloadStatus.failed &&
        task.status != NativeDownloadStatus.canceled) {
      throw PlatformException(code: 'invalid_status');
    }
    final newId = 'task-${_nextId++}';
    tasks.remove(taskId);
    tasks[newId] = NativeDownloadTask(
      taskId: newId,
      status: NativeDownloadStatus.enqueued,
      progress: task.progress,
      url: task.url,
      fileName: task.fileName,
      savedDir: task.savedDir,
      timeCreated: task.timeCreated,
    );
    return newId;
  }

  @override
  Future<void> cancel(String taskId) async {
    final task = tasks[taskId];
    if (task != null) {
      tasks[taskId] = NativeDownloadTask(
        taskId: task.taskId,
        status: NativeDownloadStatus.canceled,
        progress: task.progress,
        url: task.url,
        fileName: task.fileName,
        savedDir: task.savedDir,
        timeCreated: task.timeCreated,
      );
    }
  }

  @override
  Future<bool> open(String taskId) async => true;

  @override
  Future<void> showNotification(DownloadNotificationRequest request) async {
    notifications.add(request);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const permissionChannel = MethodChannel(
    'flutter.baseflow.com/permissions/methods',
  );
  const scanMediaChannel = BasicMessageChannel<Object?>(
    'dev.flutter.pigeon.boorusphere.StorageUtil.scanMedia',
    StorageUtil.pigeonChannelCodec,
  );

  late Directory tempDir;
  late SharedStorageHandle storage;
  late _MemoryDownloadsRepo repo;
  late _FakeSettingsRepo settingsRepo;
  late _FakeNativeDownloader native;
  late ProviderContainer container;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('downloader_test');
    storage = SharedStorageHandle(downloadPath: tempDir.path);
    Directory(storage.path).createSync(recursive: true);
    repo = _MemoryDownloadsRepo();
    settingsRepo = _FakeSettingsRepo();
    native = _FakeNativeDownloader();

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissionChannel, (call) async {
      if (call.method == 'requestPermissions') {
        final codes = call.arguments as List;
        return {for (final code in codes) code as int: 1};
      }
      if (call.method == 'checkPermissionStatus') {
        return 1;
      }
      return null;
    });
    messenger.setMockDecodedMessageHandler<Object?>(
      scanMediaChannel,
      (_) async => <Object?>[null],
    );

    container = ProviderContainer(
      overrides: [
        downloadsRepoProvider.overrideWithValue(repo),
        nativeDownloaderProvider.overrideWithValue(native),
        sharedStorageHandleProvider.overrideWithValue(storage),
        settingsRepoProvider.overrideWithValue(settingsRepo),
        versionRepoProvider.overrideWithValue(_FakeVersionRepo()),
        webClearanceRepoProvider.overrideWithValue(WebClearanceRepo(null)),
      ],
    );
  });

  tearDown(() {
    container.dispose();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissionChannel, null);
    messenger.setMockDecodedMessageHandler<Object?>(scanMediaChannel, null);
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Downloader downloader() => container.read(downloaderProvider);

  test(
    'catch-up queries only unsettled native ids and skips empty batches',
    () async {
      final progress = container.read(downloadProgressStateProvider.notifier);
      for (final id in ['cache_1', 'batch_2', 'worker']) {
        await progress.update(
          DownloadProgress(id: id, status: DownloadStatus.downloading),
        );
      }
      await progress.update(
        const DownloadProgress(
          id: 'complete',
          status: DownloadStatus.downloaded,
        ),
      );
      native.seedTask(
        id: 'worker',
        status: NativeDownloadStatus.failed,
        url: 'https://example.test/1.jpg',
        fileName: '1.jpg',
        savedDir: storage.path,
      );
      await downloader().catchUp();
      expect(
        container.read(downloadProgressByIdProvider)['worker']!.status,
        DownloadStatus.failed,
      );
      await downloader().catchUp();
      expect(native.requestedBatches, [
        ['worker'],
      ]);
    },
  );

  group('Downloader.claimFileName', () {
    test('creates missing server subfolder before probing filename', () {
      final name = downloader().claimFileName(
        'https://example.test/123.jpg',
        folder: 'Danbooru',
      );

      expect(name, '123.jpg');
      expect(Directory(p.join(storage.path, 'Danbooru')).existsSync(), isTrue);
    });

    test('bounds long stems so filenames never hit filesystem limits', () {
      final longStem = 'a' * 240;
      final name = downloader().claimFileName(
        'https://example.test/$longStem.jpg',
      );

      expect(name.length, lessThanOrEqualTo(184));
      expect(name, endsWith('.jpg'));
    });

    test('terminates on non-EEXIST FileSystemException without looping', () {
      // Occupying the folder path with a regular file forces createSync to
      // throw a non-EEXIST FileSystemException on every candidate.
      File(p.join(storage.path, 'AsFile')).writeAsStringSync('not-a-dir');

      final name = downloader().claimFileName(
        'https://example.test/123.jpg',
        folder: 'AsFile',
      );

      expect(name, '123.jpg');
    });
  });

  group('Downloader.settleCompleted & retry', () {
    test(
      'rejects non-media response, clears native row, and retry preserves sample url',
      () async {
        const post = Post(
          id: 7,
          serverId: 'danbooru',
          sampleFile: 'https://cdn.example.test/sample.jpg',
          originalFile: 'https://cdn.example.test/original.png',
        );
        const entry = DownloadEntry(id: 't1', post: post, dest: 'sample.jpg');
        repo.entries['t1'] = entry;
        repo.progresses['t1'] = const DownloadProgress(
          id: 't1',
          status: DownloadStatus.downloading,
          progress: 100,
          timestamp: 10,
        );
        native.seedTask(
          id: 't1',
          status: NativeDownloadStatus.complete,
          url: 'https://cdn.example.test/sample.jpg',
          fileName: 'sample.jpg',
          savedDir: storage.path,
          progress: 100,
        );
        final file = File(p.join(storage.path, 'sample.jpg'))
          ..writeAsStringSync('<!DOCTYPE html><html>blocked</html>');

        final settled = await downloader().settleCompleted(
          const DownloadProgress(
            id: 't1',
            status: DownloadStatus.downloaded,
            progress: 100,
            timestamp: 20,
          ),
        );

        expect(settled, isFalse);
        expect(file.existsSync(), isFalse);
        expect(native.tasks.containsKey('t1'), isFalse);
        expect(
          container.read(downloadProgressStateProvider).getById('t1').status,
          DownloadStatus.failed,
        );

        final retried = await downloader().retry(id: 't1');

        expect(retried, isTrue);
        expect(native.enqueued, hasLength(1));
        expect(
          native.enqueued.single.url,
          'https://cdn.example.test/sample.jpg',
        );
        expect(
          container.read(downloadEntryStateProvider).getById('t1').id,
          isEmpty,
        );
      },
    );

    test(
      'rejects a truncated reserved APK missing EOCD and deletes it from cache dir',
      () async {
        final apkDir = Directory(p.join(tempDir.path, 'apk'))
          ..createSync(recursive: true);
        final archive = Archive()
          ..addFile(ArchiveFile('classes.dex', 4, [1, 2, 3, 4]));
        final zipBytes = ZipEncoder().encode(archive);
        final truncated = zipBytes.sublist(0, zipBytes.length - 10);
        const apkName = 'boorusphere-3.2.0-arm64-v8a.apk';
        final apkFile = File(p.join(apkDir.path, apkName))
          ..writeAsBytesSync(truncated);

        const entry = DownloadEntry(
          id: 'apk-1',
          post: Post.appReserved,
          dest: apkName,
        );
        repo.entries['apk-1'] = entry;
        repo.progresses['apk-1'] = const DownloadProgress(
          id: 'apk-1',
          status: DownloadStatus.downloading,
          progress: 100,
          timestamp: 10,
        );
        native.seedTask(
          id: 'apk-1',
          status: NativeDownloadStatus.complete,
          url: 'https://example.test/$apkName',
          fileName: apkName,
          savedDir: apkDir.path,
          progress: 100,
        );

        final settled = await downloader().settleCompleted(
          const DownloadProgress(
            id: 'apk-1',
            status: DownloadStatus.downloaded,
            progress: 100,
            timestamp: 20,
          ),
        );

        expect(settled, isFalse);
        expect(apkFile.existsSync(), isFalse);
        expect(native.tasks.containsKey('apk-1'), isFalse);
        expect(
          container.read(downloadProgressStateProvider).getById('apk-1').status,
          DownloadStatus.failed,
        );
      },
    );
  });

  group('Downloader.pause', () {
    test(
      'does not overwrite failed verdict when racing settleCompleted',
      () async {
        const post = Post(
          id: 8,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/bad.jpg',
        );
        repo.entries['t1'] = const DownloadEntry(
          id: 't1',
          post: post,
          dest: 'bad.jpg',
        );
        repo.progresses['t1'] = const DownloadProgress(
          id: 't1',
          status: DownloadStatus.downloading,
          progress: 99,
          timestamp: 10,
        );
        native.seedTask(
          id: 't1',
          status: NativeDownloadStatus.complete,
          url: 'https://cdn.example.test/bad.jpg',
          fileName: 'bad.jpg',
          savedDir: storage.path,
          progress: 100,
        );
        File(
          p.join(storage.path, 'bad.jpg'),
        ).writeAsStringSync('<html></html>');

        native.onPause = (_) async {
          await downloader().settleCompleted(
            const DownloadProgress(
              id: 't1',
              status: DownloadStatus.downloaded,
              progress: 100,
              timestamp: 20,
            ),
          );
        };

        await downloader().pause(id: 't1');

        expect(
          container.read(downloadProgressStateProvider).getById('t1').status,
          DownloadStatus.failed,
        );
      },
    );

    test(
      'validates through settleCompleted when pause observes a complete native row',
      () async {
        const post = Post(
          id: 9,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/bad2.jpg',
        );
        repo.entries['t2'] = const DownloadEntry(
          id: 't2',
          post: post,
          dest: 'bad2.jpg',
        );
        repo.progresses['t2'] = const DownloadProgress(
          id: 't2',
          status: DownloadStatus.downloading,
          progress: 99,
          timestamp: 10,
        );
        native.seedTask(
          id: 't2',
          status: NativeDownloadStatus.complete,
          url: 'https://cdn.example.test/bad2.jpg',
          fileName: 'bad2.jpg',
          savedDir: storage.path,
          progress: 100,
        );
        final file = File(p.join(storage.path, 'bad2.jpg'))
          ..writeAsStringSync('<html></html>');

        await downloader().pause(id: 't2');

        expect(file.existsSync(), isFalse);
        expect(
          container.read(downloadProgressStateProvider).getById('t2').status,
          DownloadStatus.failed,
        );
      },
    );
  });

  group('Downloader._reenqueue', () {
    test('reuses canonical filename when replacing a failed entry', () async {
      const post = Post(
        id: 99,
        serverId: 'danbooru',
        originalFile: 'https://cdn.example.test/image.jpg',
      );
      repo.entries['batch_1'] = const DownloadEntry(
        id: 'batch_1',
        post: post,
        dest: 'image.jpg',
      );
      repo.progresses['batch_1'] = const DownloadProgress(
        id: 'batch_1',
        status: DownloadStatus.failed,
        progress: 0,
        timestamp: 10,
      );

      final retried = await downloader().retry(id: 'batch_1');

      expect(retried, isTrue);
      expect(native.enqueued, hasLength(1));
      expect(native.enqueued.single.fileName, 'image.jpg');
      expect(
        container.read(downloadEntryStateProvider).single.dest,
        'image.jpg',
      );
    });
  });

  group('Downloader.cancel & deleteContent', () {
    test('cancel on paused download removes its partial file', () async {
      const post = Post(
        id: 10,
        serverId: 'danbooru',
        originalFile: 'https://cdn.example.test/paused.jpg',
      );
      repo.entries['t-paused'] = const DownloadEntry(
        id: 't-paused',
        post: post,
        dest: 'paused.jpg',
      );
      repo.progresses['t-paused'] = const DownloadProgress(
        id: 't-paused',
        status: DownloadStatus.paused,
        progress: 40,
        timestamp: 10,
      );
      native.seedTask(
        id: 't-paused',
        status: NativeDownloadStatus.paused,
        url: 'https://cdn.example.test/paused.jpg',
        fileName: 'paused.jpg',
        savedDir: storage.path,
        progress: 40,
      );
      final partial = File(p.join(storage.path, 'paused.jpg'))
        ..writeAsBytesSync([0xFF, 0xD8, 0xFF]);

      await downloader().cancel(id: 't-paused');

      expect(partial.existsSync(), isFalse);
      expect(
        container
            .read(downloadProgressStateProvider)
            .getById('t-paused')
            .status,
        DownloadStatus.canceled,
      );
    });

    test(
      'deleteContent on paused entry marks progress canceled after removing file',
      () async {
        const post = Post(
          id: 11,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/del.jpg',
        );
        const entry = DownloadEntry(id: 't-del', post: post, dest: 'del.jpg');
        repo.entries['t-del'] = entry;
        repo.progresses['t-del'] = const DownloadProgress(
          id: 't-del',
          status: DownloadStatus.paused,
          progress: 55,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-del',
          status: NativeDownloadStatus.paused,
          url: 'https://cdn.example.test/del.jpg',
          fileName: 'del.jpg',
          savedDir: storage.path,
          progress: 55,
        );
        final partial = File(p.join(storage.path, 'del.jpg'))
          ..writeAsBytesSync([0xFF, 0xD8, 0xFF]);

        await downloader().deleteContent(entry);

        expect(partial.existsSync(), isFalse);
        expect(native.tasks.containsKey('t-del'), isFalse);
        expect(
          container.read(downloadProgressStateProvider).getById('t-del').status,
          DownloadStatus.canceled,
        );
      },
    );

    test(
      'cancel after pause removes partial file even while native task is still running',
      () async {
        const post = Post(
          id: 12,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/pausing.jpg',
        );
        repo.entries['t-pausing'] = const DownloadEntry(
          id: 't-pausing',
          post: post,
          dest: 'pausing.jpg',
        );
        repo.progresses['t-pausing'] = const DownloadProgress(
          id: 't-pausing',
          status: DownloadStatus.downloading,
          progress: 50,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-pausing',
          status: NativeDownloadStatus.running,
          url: 'https://cdn.example.test/pausing.jpg',
          fileName: 'pausing.jpg',
          savedDir: storage.path,
          progress: 50,
        );
        final partial = File(p.join(storage.path, 'pausing.jpg'))
          ..writeAsBytesSync([0xFF, 0xD8, 0xFF]);

        // Native pause sets resumable while worker is still unwinding (running).
        await downloader().pause(id: 't-pausing');
        expect(
          container
              .read(downloadProgressStateProvider)
              .getById('t-pausing')
              .status,
          DownloadStatus.paused,
        );

        await downloader().cancel(id: 't-pausing');

        expect(partial.existsSync(), isFalse);
        expect(
          container
              .read(downloadProgressStateProvider)
              .getById('t-pausing')
              .status,
          DownloadStatus.canceled,
        );
      },
    );

    test(
      'cancel during settleCompleted prevents reverting to downloaded or leaving sidecar',
      () async {
        const post = Post(
          id: 13,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/race.jpg',
        );
        repo.entries['t-race'] = const DownloadEntry(
          id: 't-race',
          post: post,
          dest: 'race.jpg',
        );
        repo.progresses['t-race'] = const DownloadProgress(
          id: 't-race',
          status: DownloadStatus.paused,
          progress: 100,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-race',
          status: NativeDownloadStatus.paused,
          url: 'https://cdn.example.test/race.jpg',
          fileName: 'race.jpg',
          savedDir: storage.path,
          progress: 100,
        );
        final file = File(p.join(storage.path, 'race.jpg'))
          ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0]);

        final scanGate = Completer<void>();
        var scanCount = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockDecodedMessageHandler<Object?>(scanMediaChannel, (_) async {
              scanCount++;
              if (scanCount == 1) {
                await scanGate.future;
              }
              return <Object?>[null];
            });

        final settling = downloader().settleCompleted(
          const DownloadProgress(
            id: 't-race',
            status: DownloadStatus.downloaded,
            progress: 100,
            timestamp: 20,
          ),
          knownSize: 4,
        );

        await Future<void>.delayed(Duration.zero);
        final cancelling = downloader().cancel(id: 't-race');
        await Future<void>.delayed(Duration.zero);
        scanGate.complete();

        final settled = await settling;
        await cancelling;

        expect(settled, isFalse);
        expect(file.existsSync(), isFalse);
        expect(
          File(p.join(storage.path, '.metadata', 'race.jpg.json')).existsSync(),
          isFalse,
        );
        expect(
          container
              .read(downloadProgressStateProvider)
              .getById('t-race')
              .status,
          DownloadStatus.canceled,
        );
      },
    );
  });

  group('Downloader.retry concurrency', () {
    test('ignores overlapping retry calls for the same failed task', () async {
      const post = Post(
        id: 14,
        serverId: 'danbooru',
        originalFile: 'https://cdn.example.test/dup.jpg',
      );
      repo.entries['t-dup'] = const DownloadEntry(
        id: 't-dup',
        post: post,
        dest: 'dup.jpg',
      );
      repo.progresses['t-dup'] = const DownloadProgress(
        id: 't-dup',
        status: DownloadStatus.failed,
        progress: 0,
        timestamp: 10,
      );
      native.seedTask(
        id: 't-dup',
        status: NativeDownloadStatus.failed,
        url: 'https://cdn.example.test/dup.jpg',
        fileName: 'dup.jpg',
        savedDir: storage.path,
      );

      final results = await Future.wait([
        downloader().retry(id: 't-dup'),
        downloader().retry(id: 't-dup'),
      ]);

      expect(results, [true, false]);
      expect(container.read(downloadEntryStateProvider), hasLength(1));
      expect(native.tasks, hasLength(1));
    });

    test(
      'notifies failure when settleCompleted rejects a non-media file',
      () async {
        const post = Post(
          id: 15,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/bad_notice.jpg',
        );
        repo.entries['t-bad'] = const DownloadEntry(
          id: 't-bad',
          post: post,
          dest: 'bad_notice.jpg',
        );
        repo.progresses['t-bad'] = const DownloadProgress(
          id: 't-bad',
          status: DownloadStatus.downloading,
          progress: 90,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-bad',
          status: NativeDownloadStatus.complete,
          url: 'https://cdn.example.test/bad_notice.jpg',
          fileName: 'bad_notice.jpg',
          savedDir: storage.path,
          progress: 100,
        );
        File(
          p.join(storage.path, 'bad_notice.jpg'),
        ).writeAsStringSync('<html>error</html>');

        final settled = await downloader().settleCompleted(
          const DownloadProgress(
            id: 't-bad',
            status: DownloadStatus.downloaded,
            progress: 100,
            timestamp: 20,
          ),
        );

        expect(settled, isFalse);
        expect(native.notifications, hasLength(1));
        expect(native.notifications.single.id, 't-bad');
        expect(native.notifications.single.title, 'bad_notice.jpg');
        expect(native.notifications.single.status, NativeDownloadStatus.failed);
      },
    );
  });

  group('Downloader early-event reconciliation and clear', () {
    test(
      'preserves early failed event emitted before enqueue entry is recorded',
      () async {
        final handle = container.read(downloaderHandleProvider);
        handle.listen(downloader().enqueueProgressEvent);

        native.onEnqueue = (taskId, _) async {
          native.tasks[taskId] = NativeDownloadTask(
            taskId: taskId,
            status: NativeDownloadStatus.failed,
            progress: 0,
            url: native.tasks[taskId]!.url,
            fileName: native.tasks[taskId]!.fileName,
            savedDir: native.tasks[taskId]!.savedDir,
            timeCreated: 2000,
          );
          handle.onProgress(taskId, NativeDownloadStatus.failed, 0);
        };

        const post = Post(
          id: 16,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/early_fail.jpg',
        );
        final id = await downloader().download(post, preferCache: false);

        expect(id, isNotNull);
        expect(
          container.read(downloadProgressStateProvider).getById(id!).status,
          DownloadStatus.failed,
        );
      },
    );

    test(
      'reconciles early completion emitted during resume before rekey finishes',
      () async {
        final handle = container.read(downloaderHandleProvider);
        handle.listen(downloader().enqueueProgressEvent);

        const post = Post(
          id: 17,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/early_resume.jpg',
        );
        repo.entries['t-old'] = const DownloadEntry(
          id: 't-old',
          post: post,
          dest: 'early_resume.jpg',
        );
        repo.progresses['t-old'] = const DownloadProgress(
          id: 't-old',
          status: DownloadStatus.paused,
          progress: 50,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-old',
          status: NativeDownloadStatus.paused,
          url: 'https://cdn.example.test/early_resume.jpg',
          fileName: 'early_resume.jpg',
          savedDir: storage.path,
          progress: 50,
        );
        final destFile = File(p.join(storage.path, 'early_resume.jpg'))
          ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0]);

        native.onResume = (taskId) async {
          const newId = 't-resumed';
          native.tasks.remove(taskId);
          native.seedTask(
            id: newId,
            status: NativeDownloadStatus.complete,
            url: 'https://cdn.example.test/early_resume.jpg',
            fileName: 'early_resume.jpg',
            savedDir: storage.path,
            progress: 100,
          );
          handle.onProgress(newId, NativeDownloadStatus.complete, 100);
          return newId;
        };

        // Ensure size probe falls back cleanly to media-header check when no
        // HTTP server is listening.
        expect(destFile.existsSync(), isTrue);

        await downloader().resume(id: 't-old');

        expect(
          container
              .read(downloadProgressStateProvider)
              .getById('t-resumed')
              .status,
          DownloadStatus.downloaded,
        );
      },
    );

    test(
      'clear removes partial file for paused entry but keeps downloaded file',
      () async {
        const postPaused = Post(
          id: 18,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/partial_clear.jpg',
        );
        repo.entries['t-clear-paused'] = const DownloadEntry(
          id: 't-clear-paused',
          post: postPaused,
          dest: 'partial_clear.jpg',
        );
        repo.progresses['t-clear-paused'] = const DownloadProgress(
          id: 't-clear-paused',
          status: DownloadStatus.paused,
          progress: 40,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-clear-paused',
          status: NativeDownloadStatus.paused,
          url: 'https://cdn.example.test/partial_clear.jpg',
          fileName: 'partial_clear.jpg',
          savedDir: storage.path,
          progress: 40,
        );
        final partialFile = File(p.join(storage.path, 'partial_clear.jpg'))
          ..writeAsBytesSync([1, 2, 3]);

        const postDone = Post(
          id: 19,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/done_clear.jpg',
        );
        repo.entries['t-clear-done'] = const DownloadEntry(
          id: 't-clear-done',
          post: postDone,
          dest: 'done_clear.jpg',
        );
        repo.progresses['t-clear-done'] = const DownloadProgress(
          id: 't-clear-done',
          status: DownloadStatus.downloaded,
          progress: 100,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-clear-done',
          status: NativeDownloadStatus.complete,
          url: 'https://cdn.example.test/done_clear.jpg',
          fileName: 'done_clear.jpg',
          savedDir: storage.path,
          progress: 100,
        );
        final doneFile = File(p.join(storage.path, 'done_clear.jpg'))
          ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0]);

        await downloader().clear(id: 't-clear-paused');
        await downloader().clear(id: 't-clear-done');

        expect(partialFile.existsSync(), isFalse);
        expect(doneFile.existsSync(), isTrue);
        expect(repo.entries, isEmpty);
      },
    );
  });

  group('Downloader rekey and settlement race guards', () {
    test(
      'clear during resume aborts rekeyed task and deletes partial file',
      () async {
        const post = Post(
          id: 20,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/rekey_clear.jpg',
        );
        repo.entries['t-rk'] = const DownloadEntry(
          id: 't-rk',
          post: post,
          dest: 'rekey_clear.jpg',
        );
        repo.progresses['t-rk'] = const DownloadProgress(
          id: 't-rk',
          status: DownloadStatus.paused,
          progress: 40,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-rk',
          status: NativeDownloadStatus.paused,
          url: 'https://cdn.example.test/rekey_clear.jpg',
          fileName: 'rekey_clear.jpg',
          savedDir: storage.path,
          progress: 40,
        );
        final partialFile = File(p.join(storage.path, 'rekey_clear.jpg'))
          ..writeAsBytesSync([1, 2, 3]);

        final gate = Completer<String?>();
        native.onResume = (_) => gate.future;

        final resuming = downloader().resume(id: 't-rk');
        await Future<void>.delayed(Duration.zero);

        await downloader().clear(id: 't-rk');
        native.seedTask(
          id: 't-rk-new',
          status: NativeDownloadStatus.enqueued,
          url: 'https://cdn.example.test/rekey_clear.jpg',
          fileName: 'rekey_clear.jpg',
          savedDir: storage.path,
          progress: 40,
        );
        gate.complete('t-rk-new');
        await resuming;

        expect(container.read(downloadEntryStateProvider), isEmpty);
        expect(native.tasks.containsKey('t-rk-new'), isFalse);
        expect(native.removed.any((r) => r.taskId == 't-rk-new'), isTrue);
        expect(partialFile.existsSync(), isFalse);
      },
    );

    test(
      'cancel during resume aborts rekeyed task and deletes partial file',
      () async {
        const post = Post(
          id: 21,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/rekey_cancel.jpg',
        );
        repo.entries['t-rc'] = const DownloadEntry(
          id: 't-rc',
          post: post,
          dest: 'rekey_cancel.jpg',
        );
        repo.progresses['t-rc'] = const DownloadProgress(
          id: 't-rc',
          status: DownloadStatus.paused,
          progress: 30,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-rc',
          status: NativeDownloadStatus.paused,
          url: 'https://cdn.example.test/rekey_cancel.jpg',
          fileName: 'rekey_cancel.jpg',
          savedDir: storage.path,
          progress: 30,
        );
        final partialFile = File(p.join(storage.path, 'rekey_cancel.jpg'))
          ..writeAsBytesSync([1, 2, 3]);

        final gate = Completer<String?>();
        native.onResume = (_) => gate.future;

        final resuming = downloader().resume(id: 't-rc');
        await Future<void>.delayed(Duration.zero);

        await downloader().cancel(id: 't-rc');
        native.seedTask(
          id: 't-rc-new',
          status: NativeDownloadStatus.enqueued,
          url: 'https://cdn.example.test/rekey_cancel.jpg',
          fileName: 'rekey_cancel.jpg',
          savedDir: storage.path,
          progress: 30,
        );
        gate.complete('t-rc-new');
        await resuming;

        expect(
          container.read(downloadEntryStateProvider).getById('t-rc').id,
          't-rc',
        );
        expect(
          container.read(downloadProgressStateProvider).getById('t-rc').status,
          DownloadStatus.canceled,
        );
        expect(native.tasks.containsKey('t-rc-new'), isFalse);
        expect(partialFile.existsSync(), isFalse);
      },
    );

    test(
      'clear during retry aborts rekeyed task and does not resurrect entry',
      () async {
        const post = Post(
          id: 22,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/rekey_retry.jpg',
        );
        repo.entries['t-rr'] = const DownloadEntry(
          id: 't-rr',
          post: post,
          dest: 'rekey_retry.jpg',
        );
        repo.progresses['t-rr'] = const DownloadProgress(
          id: 't-rr',
          status: DownloadStatus.failed,
          progress: 0,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-rr',
          status: NativeDownloadStatus.failed,
          url: 'https://cdn.example.test/rekey_retry.jpg',
          fileName: 'rekey_retry.jpg',
          savedDir: storage.path,
        );

        final gate = Completer<String?>();
        native.onRetry = (_) => gate.future;

        final retrying = downloader().retry(id: 't-rr');
        await Future<void>.delayed(Duration.zero);

        await downloader().clear(id: 't-rr');
        native.seedTask(
          id: 't-rr-new',
          status: NativeDownloadStatus.enqueued,
          url: 'https://cdn.example.test/rekey_retry.jpg',
          fileName: 'rekey_retry.jpg',
          savedDir: storage.path,
        );
        gate.complete('t-rr-new');
        final restarted = await retrying;

        expect(restarted, isFalse);
        expect(container.read(downloadEntryStateProvider), isEmpty);
        expect(native.tasks.containsKey('t-rr-new'), isFalse);
      },
    );

    test(
      'clear during settleCompleted size probe does not leave orphan failed progress or delete sibling',
      () async {
        final prevOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = prevOverrides);

        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final headRequested = Completer<void>();
        final allowHeadResponse = Completer<void>();
        server.listen((req) async {
          if (!headRequested.isCompleted) headRequested.complete();
          await allowHeadResponse.future;
          if (req.method == 'HEAD') {
            req.response.statusCode = HttpStatus.methodNotAllowed;
            await req.response.close();
            return;
          }
          req.response.statusCode = HttpStatus.partialContent;
          req.response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes 0-0/9999',
          );
          req.response.add(const [0xFF]);
          await req.response.close();
        });

        final url = 'http://127.0.0.1:${server.port}/truncated.jpg';
        const post = Post(
          id: 23,
          serverId: 'danbooru',
          originalFile: 'https://cdn.example.test/truncated.jpg',
        );
        repo.entries['t-settle'] = const DownloadEntry(
          id: 't-settle',
          post: post,
          dest: 'truncated.jpg',
        );
        repo.progresses['t-settle'] = const DownloadProgress(
          id: 't-settle',
          status: DownloadStatus.downloading,
          progress: 90,
          timestamp: 10,
        );
        native.seedTask(
          id: 't-settle',
          status: NativeDownloadStatus.complete,
          url: url,
          fileName: 'truncated.jpg',
          savedDir: storage.path,
          progress: 100,
        );
        final file = File(p.join(storage.path, 'truncated.jpg'))
          ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0]);

        final settling = downloader().settleCompleted(
          const DownloadProgress(
            id: 't-settle',
            status: DownloadStatus.downloaded,
            progress: 100,
            timestamp: 20,
          ),
        );

        await headRequested.future;
        await container.read(downloadEntryStateProvider.notifier).clear();
        await container.read(downloadProgressStateProvider.notifier).clear();
        // A newer entry claiming the same destination must keep its file.
        await container
            .read(downloadEntryStateProvider.notifier)
            .add(
              const DownloadEntry(
                id: 't-sibling',
                post: post,
                dest: 'truncated.jpg',
              ),
            );
        file.writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 0x00]);

        allowHeadResponse.complete();
        final settled = await settling;

        expect(settled, isFalse);
        expect(
          container
              .read(downloadProgressStateProvider)
              .getById('t-settle')
              .status,
          DownloadStatus.empty,
        );
        expect(native.notifications, isEmpty);
        expect(file.existsSync(), isTrue);
      },
    );
  });
}
