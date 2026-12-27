import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_entry.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_progress.dart';
import 'package:boorusphere/data/repository/downloads/user_download_repo.dart';
import 'package:boorusphere/data/repository/favorite_post/user_favorite_post_repo.dart';
import 'package:boorusphere/data/repository/search_history/user_search_history.dart';
import 'package:boorusphere/data/repository/server/user_server_repo.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/data/repository/tags_blocker/booru_tags_blocker_repo.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/version_repo.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/data_backup/data_backup.dart';
import 'package:boorusphere/presentation/provider/data_backup/entity/backup_option.dart';
import 'package:boorusphere/presentation/provider/data_backup/entity/backup_result.dart';
import 'package:boorusphere/presentation/provider/data_backup/periodic_backup_runner.dart';
import 'package:boorusphere/presentation/provider/data_backup/telegram_backup_service.dart';
import 'package:boorusphere/presentation/provider/settings/periodic_backup_state.dart';
import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:boorusphere/presentation/screens/settings/data_backup_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../utils/hive.dart';
import '../../state/app_version_test.dart';

class _FastFailingBackupState extends DataBackupState {
  _FastFailingBackupState({this.emitImported = false});

  final bool emitImported;

  @override
  Future<bool> backup({
    BackupOption option = const BackupOption(),
    String? passphrase,
  }) async {
    state = const BackupResult.loading(DataBackupType.backup);
    await Future<void>.delayed(Duration.zero);
    state = emitImported
        ? const BackupResult.imported(
            'test.zip',
            stores: {BackupStore.settings: 1},
          )
        : DataBackupState.backupError;
    return true;
  }
}

class _PersistentMemorySettingsRepo extends UserSettingsRepo {
  _PersistentMemorySettingsRepo() : super(null);

  @override
  bool get isPersistent => true;
}

class _FakeTelegramBackupFileState extends DataBackupState {
  _FakeTelegramBackupFileState(this._file);

  final File _file;

  @override
  Future<File?> createBackupForTelegram() async => _file;
}

class _FakeTelegramBackupService extends TelegramBackupService {
  _FakeTelegramBackupService({this.gate, this.result = TelegramResult.success});

  final Completer<TelegramResult>? gate;
  TelegramResult result;
  final List<File> sentFiles = [];

  @override
  TelegramResult? build() => null;

  @override
  Future<TelegramResult> sendBackupFile(File file) async {
    sentFiles.add(file);
    final answer = gate != null ? await gate!.future : result;
    state = answer;
    return answer;
  }
}

class _FakeVersionRepo implements VersionRepo {
  @override
  AppVersion get current => const AppVersion(major: 3, minor: 2, patch: 0);

  @override
  Future<AppVersion> fetch() async => current;
}

class _StubSharedStorageHandle extends SharedStorageHandle {
  _StubSharedStorageHandle({required super.downloadPath});

  @override
  Future<bool> init() async {
    Directory(path).createSync(recursive: true);
    return true;
  }

  @override
  Future<void> rescan() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const storageChannel = MethodChannel(
    'dev.flutter.pigeon.boorusphere.StorageUtil',
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    messenger.setMockMethodCallHandler(storageChannel, (call) async => null);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(storageChannel, null);
  });

  group('DataBackupPage loading dialog', () {
    testWidgets(
      'dismisses loading dialog when backup settles before dialog frame',
      (tester) async {
        final settings = _PersistentMemorySettingsRepo();
        final backupState = _FastFailingBackupState();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              envRepoProvider.overrideWithValue(FakeEnvRepo()),
              settingsRepoProvider.overrideWithValue(settings),
              dataBackupStateProvider.overrideWith(() => backupState),
            ],
            child: TranslationProvider(
              child: const MaterialApp(home: DataBackupPage()),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text(t.dataBackup.backup.title));
        await tester.pumpAndSettle();

        await tester.tap(find.text(t.backup));
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsNothing);
        expect(find.text(t.dataBackup.backup.loading), findsNothing);
      },
    );

    testWidgets(
      'dismisses loading dialog without popping restart dialog on fast import',
      (tester) async {
        final settings = _PersistentMemorySettingsRepo();
        final backupState = _FastFailingBackupState(emitImported: true);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              envRepoProvider.overrideWithValue(FakeEnvRepo()),
              settingsRepoProvider.overrideWithValue(settings),
              dataBackupStateProvider.overrideWith(() => backupState),
            ],
            child: TranslationProvider(
              child: const MaterialApp(home: DataBackupPage()),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text(t.dataBackup.backup.title));
        await tester.pumpAndSettle();

        await tester.tap(find.text(t.backup));
        await tester.pumpAndSettle();

        expect(find.text(t.dataBackup.backup.loading), findsNothing);
        expect(find.text(t.dataBackup.restore.restartNow), findsOneWidget);
      },
    );

    testWidgets(
      'Backup now still stamps lastBackupTime if user leaves page mid-upload',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('backup_now_widget_');
        addTearDown(() {
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        });
        final archive = File('${dir.path}/test.zip')..writeAsBytesSync([1, 2]);
        final gate = Completer<TelegramResult>();
        final telegram = _FakeTelegramBackupService(gate: gate);
        final settings = _PersistentMemorySettingsRepo();
        await settings.put(Setting.periodicBackupEnabled, true);
        await settings.put(Setting.telegramBackupEnabled, true);
        await settings.put(Setting.telegramChatId, '-100123');
        await settings.put(Setting.telegramBotToken, '123:abc');

        late ProviderContainer container;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              envRepoProvider.overrideWithValue(FakeEnvRepo()),
              settingsRepoProvider.overrideWithValue(settings),
              dataBackupStateProvider.overrideWith(
                () => _FakeTelegramBackupFileState(archive),
              ),
              telegramBackupServiceProvider.overrideWith(() => telegram),
            ],
            child: TranslationProvider(
              child: MaterialApp(
                home: Builder(
                  builder: (context) {
                    container = ProviderScope.containerOf(context);
                    return ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const DataBackupPage(),
                          ),
                        );
                      },
                      child: const Text('open'),
                    );
                  },
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text(t.periodicBackup.telegram.backupNow),
          200,
        );
        await tester.ensureVisible(
          find.text(t.periodicBackup.telegram.backupNow),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(t.periodicBackup.telegram.backupNow));
        await tester.pump();

        expect(telegram.sentFiles, hasLength(1));

        // Pop DataBackupPage while the Telegram upload is still in flight.
        Navigator.of(tester.element(find.byType(DataBackupPage))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(DataBackupPage), findsNothing);

        gate.complete(TelegramResult.success);
        await tester.pumpAndSettle();

        expect(
          container.read(periodicBackupSettingStateProvider).lastBackupTime,
          isNotNull,
        );
      },
    );
  });

  group('PeriodicBackupRunner', () {
    const pathProviderChannel = MethodChannel(
      'plugins.flutter.io/path_provider',
    );
    final hiveContainer = HiveTestContainer();
    late Directory tempRoot;

    setUpAll(() async {
      await UserServerRepo.prepare();
      await BooruTagsBlockerRepo.prepare();
      await UserFavoritePostRepo.prepare();
      await UserSearchHistoryRepo.prepare();
      await UserSettingsRepo.prepare();
      await Hive.openBox<DownloadEntry>(UserDownloadsRepo.entryKey);
      await Hive.openBox<DownloadProgress>(UserDownloadsRepo.progressKey);
    });

    setUp(() async {
      tempRoot = Directory.systemTemp.createTempSync('data_backup_test_');
      messenger.setMockMethodCallHandler(pathProviderChannel, (call) async {
        if (call.method == 'getTemporaryDirectory') return tempRoot.path;
        return null;
      });
      await Hive.box(UserSettingsRepo.key).clear();
    });

    tearDown(() {
      messenger.setMockMethodCallHandler(pathProviderChannel, null);
      if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
    });

    tearDownAll(hiveContainer.dispose);

    ProviderContainer makeContainer(_FakeTelegramBackupService telegram) {
      final storage = _StubSharedStorageHandle(downloadPath: tempRoot.path);
      return ProviderContainer(
        overrides: [
          sharedStorageHandleProvider.overrideWithValue(storage),
          defaultServersProvider.overrideWithValue(const {}),
          versionRepoProvider.overrideWithValue(_FakeVersionRepo()),
          telegramBackupServiceProvider.overrideWith(() => telegram),
        ],
      );
    }

    test('settings-only backup never reads excluded repositories', () async {
      final container = ProviderContainer(
        overrides: [
          sharedStorageHandleProvider.overrideWithValue(
            _StubSharedStorageHandle(downloadPath: tempRoot.path),
          ),
          versionRepoProvider.overrideWithValue(_FakeVersionRepo()),
          favoritePostRepoProvider.overrideWith(
            (_) => throw StateError('favorites'),
          ),
          tagsBlockerRepoProvider.overrideWith(
            (_) => throw StateError('blocked'),
          ),
          serverRepoProvider.overrideWith((_) => throw StateError('servers')),
          searchHistoryRepoProvider.overrideWith(
            (_) => throw StateError('history'),
          ),
          downloadsRepoProvider.overrideWith(
            (_) => throw StateError('downloads'),
          ),
        ],
      );
      addTearDown(container.dispose);
      final file = await container
          .read(dataBackupStateProvider.notifier)
          .runScheduledBackup(
            option: const BackupOption(
              server: false,
              blockedTags: false,
              favoritePost: false,
              searchHistory: false,
            ),
          );
      expect(file, isNotNull);
      final archive = ZipDecoder().decodeBytes(await file!.readAsBytes());
      expect(
        archive.files.map((it) => it.name),
        unorderedEquals([
          '${DataBackupState.appId}.json',
          '${UserSettingsRepo.key}.json',
        ]),
      );
    });

    test(
      'maybeRun backs up quietly and sends to Telegram when enabled',
      () async {
        final telegram = _FakeTelegramBackupService();
        final container = makeContainer(telegram);
        addTearDown(container.dispose);

        final periodic = container.read(
          periodicBackupSettingStateProvider.notifier,
        );
        await periodic.setEnabled(true);
        await periodic.setTelegramEnabled(true);
        await periodic.setTelegramChatId('-100123');
        await periodic.setTelegramBotToken('123:abc');

        final states = <BackupResult>[];
        final sub = container.listen(
          dataBackupStateProvider,
          (_, next) => states.add(next),
        );
        addTearDown(sub.close);

        await container.read(periodicBackupRunnerProvider).maybeRun();

        expect(states, isEmpty);
        expect(telegram.sentFiles, hasLength(1));
        expect(telegram.sentFiles.single.existsSync(), isTrue);
        expect(
          container.read(periodicBackupSettingStateProvider).lastBackupTime,
          isNotNull,
        );
      },
    );

    test('creates a due local backup while Telegram is failing', () async {
      final telegram = _FakeTelegramBackupService(
        result: TelegramResult.networkError,
      );
      final container = makeContainer(telegram);
      addTearDown(container.dispose);
      final periodic = container.read(
        periodicBackupSettingStateProvider.notifier,
      );
      await periodic.setEnabled(true);
      await periodic.setTelegramEnabled(true);
      await periodic.setTelegramChatId('-100123');
      await periodic.setTelegramBotToken('123:abc');
      await container.read(periodicBackupRunnerProvider).maybeRun();
      final old = DateTime.now().subtract(const Duration(days: 2));
      await periodic.setLastBackupTime(old);
      await container.read(periodicBackupRunnerProvider).maybeRun();
      expect(telegram.sentFiles[1].path, isNot(telegram.sentFiles[0].path));
      expect(
        container
            .read(periodicBackupSettingStateProvider)
            .lastBackupTime!
            .isAfter(old),
        isTrue,
      );
    });

    test('old upload preserves a newer pending manual backup', () async {
      final gate = Completer<TelegramResult>();
      final telegram = _FakeTelegramBackupService(gate: gate);
      final container = makeContainer(telegram);
      addTearDown(container.dispose);
      final periodic = container.read(
        periodicBackupSettingStateProvider.notifier,
      );
      await periodic.setEnabled(true);
      await periodic.setTelegramEnabled(true);
      await periodic.setTelegramChatId('-100123');
      await periodic.setTelegramBotToken('123:abc');
      await periodic.setMaxBackupCount(1);
      final upload = container.read(periodicBackupRunnerProvider).maybeRun();
      while (telegram.sentFiles.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await container.read(dataBackupStateProvider.notifier).backup();
      final settings = container.read(settingsRepoProvider);
      final newer = settings.get(Setting.telegramPendingBackupPath, or: '');
      expect(newer, isNot(telegram.sentFiles.single.path));
      expect(telegram.sentFiles.single.existsSync(), isTrue);
      gate.complete(TelegramResult.success);
      await upload;
      expect(settings.get(Setting.telegramPendingBackupPath, or: ''), newer);
    });

    test('encryption replaces a plaintext pending archive', () async {
      final telegram = _FakeTelegramBackupService(
        result: TelegramResult.networkError,
      );
      final container = makeContainer(telegram);
      addTearDown(container.dispose);
      final periodic = container.read(
        periodicBackupSettingStateProvider.notifier,
      );
      await periodic.setEnabled(true);
      await periodic.setTelegramEnabled(true);
      await periodic.setTelegramChatId('-100123');
      await periodic.setTelegramBotToken('123:abc');
      await container.read(periodicBackupRunnerProvider).maybeRun();
      final old = telegram.sentFiles.single;
      await periodic.setPassphrase('test passphrase');
      await periodic.setEncryption(true);
      telegram.result = TelegramResult.success;
      await container.read(periodicBackupRunnerProvider).maybeRun();
      expect(telegram.sentFiles.last.path, isNot(old.path));
      expect(telegram.sentFiles.last.path, endsWith('.enc'));
    });

    test(
      'a changed passphrase replaces the pending encrypted archive',
      () async {
        final telegram = _FakeTelegramBackupService(
          result: TelegramResult.networkError,
        );
        final container = makeContainer(telegram);
        addTearDown(container.dispose);
        final periodic = container.read(
          periodicBackupSettingStateProvider.notifier,
        );
        await periodic.setEnabled(true);
        await periodic.setTelegramEnabled(true);
        await periodic.setTelegramChatId('-100123');
        await periodic.setTelegramBotToken('123:abc');
        await periodic.setPassphrase('first passphrase');
        await periodic.setEncryption(true);
        await container.read(periodicBackupRunnerProvider).maybeRun();
        final old = telegram.sentFiles.single;
        await periodic.setPassphrase('new passphrase');
        telegram.result = TelegramResult.success;
        await container.read(periodicBackupRunnerProvider).maybeRun();
        expect(telegram.sentFiles.last.path, isNot(old.path));
        expect(telegram.sentFiles.last.path, endsWith('.enc'));
      },
    );

    test(
      'Telegram service refuses plaintext when encryption is enabled',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final periodic = container.read(
          periodicBackupSettingStateProvider.notifier,
        );
        await periodic.setTelegramChatId('-100123');
        await periodic.setTelegramBotToken('123:abc');
        await periodic.setPassphrase('passphrase');
        await periodic.setEncryption(true);
        final file = File('${tempRoot.path}/plain.zip')
          ..writeAsBytesSync([0x50, 0x4b, 1]);
        expect(
          await container
              .read(telegramBackupServiceProvider.notifier)
              .sendBackupFile(file),
          TelegramResult.unknownError,
        );
      },
    );

    test('retries a failed Telegram upload using the same archive', () async {
      final telegram = _FakeTelegramBackupService(
        result: TelegramResult.networkError,
      );
      final container = makeContainer(telegram);
      addTearDown(container.dispose);
      final periodic = container.read(
        periodicBackupSettingStateProvider.notifier,
      );
      await periodic.setEnabled(true);
      await periodic.setTelegramEnabled(true);
      await periodic.setTelegramChatId('-100123');
      await periodic.setTelegramBotToken('123:abc');

      await container.read(periodicBackupRunnerProvider).maybeRun();
      telegram.result = TelegramResult.success;
      await container.read(periodicBackupRunnerProvider).maybeRun();
      expect(telegram.sentFiles, hasLength(2));
      expect(telegram.sentFiles[1].path, telegram.sentFiles[0].path);
      await container.read(periodicBackupRunnerProvider).maybeRun();
      expect(telegram.sentFiles, hasLength(2));
    });
  });
}
