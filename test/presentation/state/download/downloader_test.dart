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
import 'package:boorusphere/pigeon/storage_util.pi.dart';
import 'package:boorusphere/presentation/provider/data_backup/data_backup.dart';
import 'package:boorusphere/presentation/provider/download/download_state.dart';
import 'package:boorusphere/presentation/provider/download/downloader.dart';
import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:flutter/services.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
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

class _FakeNativeDownloader {
  final Map<String, Map<String, Object?>> tasks = {};
  final List<({String taskId, bool shouldDeleteContent})> removed = [];
  final List<Map<String, Object?>> enqueued = [];
  Future<void> Function(String taskId)? onPause;
  int _nextId = 1;

  void seedTask({
    required String id,
    required int status,
    required String url,
    required String fileName,
    required String savedDir,
    int progress = 0,
  }) {
    tasks[id] = {
      'task_id': id,
      'status': status,
      'progress': progress,
      'url': url,
      'file_name': fileName,
      'saved_dir': savedDir,
      'time_created': 1000,
      'allow_cellular': true,
    };
  }

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'initialize':
        return null;
      case 'enqueue':
        final args = Map<String, Object?>.from(call.arguments as Map);
        final id = 'task-${_nextId++}';
        enqueued.add(args);
        tasks[id] = {
          'task_id': id,
          'status': DownloadTaskStatus.enqueued.index,
          'progress': 0,
          'url': args['url'],
          'file_name': args['file_name'],
          'saved_dir': args['saved_dir'],
          'time_created': 2000,
          'allow_cellular': true,
        };
        return id;
      case 'loadTasks':
        return tasks.values.toList();
      case 'remove':
        final args = Map<String, Object?>.from(call.arguments as Map);
        final id = args['task_id']! as String;
        final shouldDelete = args['should_delete_content'] as bool? ?? false;
        removed.add((taskId: id, shouldDeleteContent: shouldDelete));
        final task = tasks.remove(id);
        if (shouldDelete && task != null) {
          final file = File(
            p.join(task['saved_dir']! as String, task['file_name']! as String),
          );
          if (file.existsSync()) file.deleteSync();
        }
        return null;
      case 'pause':
        final args = Map<String, Object?>.from(call.arguments as Map);
        final id = args['task_id']! as String;
        final hook = onPause;
        if (hook != null) {
          await hook(id);
        }
        return null;
      case 'retry':
        final args = Map<String, Object?>.from(call.arguments as Map);
        final id = args['task_id']! as String;
        final task = tasks[id];
        if (task == null) {
          throw PlatformException(code: 'invalid_task_id');
        }
        final status = task['status']! as int;
        if (status != DownloadTaskStatus.failed.index &&
            status != DownloadTaskStatus.canceled.index) {
          throw PlatformException(code: 'invalid_status');
        }
        final newId = 'task-${_nextId++}';
        tasks.remove(id);
        tasks[newId] = {
          ...task,
          'task_id': newId,
          'status': DownloadTaskStatus.enqueued.index,
        };
        return newId;
      case 'cancel':
        final args = Map<String, Object?>.from(call.arguments as Map);
        final id = args['task_id']! as String;
        final task = tasks[id];
        if (task != null) {
          task['status'] = DownloadTaskStatus.canceled.index;
        }
        return null;
      default:
        return null;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const downloaderChannel = MethodChannel('vn.hunghd/downloader');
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
    messenger.setMockMethodCallHandler(downloaderChannel, native.handle);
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

    if (!FlutterDownloader.initialized) {
      await FlutterDownloader.initialize();
    }

    container = ProviderContainer(
      overrides: [
        downloadsRepoProvider.overrideWithValue(repo),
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
    messenger.setMockMethodCallHandler(downloaderChannel, null);
    messenger.setMockMethodCallHandler(permissionChannel, null);
    messenger.setMockDecodedMessageHandler<Object?>(scanMediaChannel, null);
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Downloader downloader() => container.read(downloaderProvider);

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
          status: DownloadTaskStatus.complete.index,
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
          native.enqueued.single['url'],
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
          status: DownloadTaskStatus.complete.index,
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
          status: DownloadTaskStatus.complete.index,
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
          status: DownloadTaskStatus.complete.index,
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
      expect(native.enqueued.single['file_name'], 'image.jpg');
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
        status: DownloadTaskStatus.paused.index,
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
          status: DownloadTaskStatus.paused.index,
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
          status: DownloadTaskStatus.running.index,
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
          status: DownloadTaskStatus.paused.index,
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
        status: DownloadTaskStatus.failed.index,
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
  });
}
