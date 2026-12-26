import 'dart:io';

import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_entry.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_progress.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/data/repository/web_clearance/web_clearance_repo.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/downloads_repo.dart';
import 'package:boorusphere/domain/repository/version_repo.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/data_backup/data_backup.dart';
import 'package:boorusphere/presentation/provider/download/download_state.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:boorusphere/presentation/screens/downloads/download_entry_view.dart';
import 'package:cached_network_image_ce/cached_network_image.dart'
    hide DownloadProgress;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;

class _StubDownloadsRepo implements DownloadsRepo {
  _StubDownloadsRepo(this.entries, this.progresses);

  final List<DownloadEntry> entries;
  final List<DownloadProgress> progresses;

  @override
  Future<void> addEntry(DownloadEntry entry) async {}

  @override
  Future<void> removeEntry(String id) async {}

  @override
  Future<void> updateProgress(DownloadProgress progress) async {}

  @override
  Future<void> removeProgress(String id) async {}

  @override
  Future<Set<String>> clearEntries() async => const {};

  @override
  Future<void> clearProgresses() async {}

  @override
  Iterable<DownloadEntry> getEntries() => entries;

  @override
  Iterable<DownloadProgress> getProgresses() => progresses;

  @override
  Future<BackupItem> export() => throw UnimplementedError();

  @override
  Future<int?> import(String src) => throw UnimplementedError();
}

class _StubServerState extends ServerState {
  @override
  Iterable<Server> build() => const [Server(id: 'danbooru', alias: 'Danbooru')];
}

class _StubVersionRepo implements VersionRepo {
  @override
  AppVersion get current => const AppVersion(major: 3, minor: 2, patch: 0);

  @override
  Future<AppVersion> fetch() async => current;
}

class _MockCacheManager extends Mock implements DefaultCacheManager {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late SharedStorageHandle storage;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('download_entry_menu_test');
    storage = SharedStorageHandle(downloadPath: tempDir.path);
    Directory(storage.path).createSync(recursive: true);

    final mockCache = _MockCacheManager();
    when(
      () => mockCache.getImageFile(
        any(),
        key: any(named: 'key'),
        headers: any(named: 'headers'),
        withProgress: any(named: 'withProgress'),
        maxHeight: any(named: 'maxHeight'),
        maxWidth: any(named: 'maxWidth'),
      ),
    ).thenAnswer((_) => const Stream.empty());
    when(
      () => mockCache.getFileStream(
        any(),
        key: any(named: 'key'),
        headers: any(named: 'headers'),
        withProgress: any(named: 'withProgress'),
      ),
    ).thenAnswer((_) => const Stream.empty());
    CachedNetworkImageProvider.defaultCacheManager = mockCache;
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Widget buildRow(DownloadEntry entry, DownloadProgress progress) {
    return ProviderScope(
      overrides: [
        downloadsRepoProvider.overrideWithValue(
          _StubDownloadsRepo([entry], [progress]),
        ),
        sharedStorageHandleProvider.overrideWithValue(storage),
        downloadedFileExistsProvider(
          entry.dest,
        ).overrideWith((ref) async => storage.fileExists(entry.dest)),
        serverStateProvider.overrideWith(_StubServerState.new),
        versionRepoProvider.overrideWithValue(_StubVersionRepo()),
        webClearanceRepoProvider.overrideWithValue(WebClearanceRepo(null)),
      ],
      child: TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: DownloadEntryView(entry: entry, groupByServer: false),
          ),
        ),
      ),
    );
  }

  const post = Post(
    id: 42,
    serverId: 'danbooru',
    previewFile: 'https://example.test/preview.jpg',
  );
  const entry = DownloadEntry(id: 't1', post: post, dest: '42.jpg');

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('pending row offers Cancel in popup menu', (tester) async {
    await tester.pumpWidget(
      buildRow(
        entry,
        const DownloadProgress(
          id: 't1',
          status: DownloadStatus.pending,
          progress: 0,
        ),
      ),
    );
    await openMenu(tester);

    expect(find.text(t.cancel), findsOneWidget);
    expect(find.text(t.downloads.deleteFile), findsNothing);
    expect(find.text(t.clear), findsNothing);
  });

  testWidgets(
    'paused row with partial file on disk hides Delete file and offers Resume and Cancel',
    (tester) async {
      File(p.join(storage.path, '42.jpg')).writeAsBytesSync([1, 2, 3]);
      await tester.pumpWidget(
        buildRow(
          entry,
          const DownloadProgress(
            id: 't1',
            status: DownloadStatus.paused,
            progress: 45,
          ),
        ),
      );
      await openMenu(tester);

      expect(find.text(t.downloads.resume), findsOneWidget);
      expect(find.text(t.cancel), findsOneWidget);
      expect(find.text(t.clear), findsOneWidget);
      expect(find.text(t.downloads.deleteFile), findsNothing);
    },
  );

  testWidgets(
    'downloading row with partial file on disk hides Delete file and offers Pause and Cancel',
    (tester) async {
      File(p.join(storage.path, '42.jpg')).writeAsBytesSync([1, 2, 3]);
      await tester.pumpWidget(
        buildRow(
          entry,
          const DownloadProgress(
            id: 't1',
            status: DownloadStatus.downloading,
            progress: 60,
          ),
        ),
      );
      await openMenu(tester);

      expect(find.text(t.downloads.pause), findsOneWidget);
      expect(find.text(t.cancel), findsOneWidget);
      expect(find.text(t.downloads.deleteFile), findsNothing);
    },
  );

  testWidgets('downloaded row with file on disk offers Delete file and Clear', (
    tester,
  ) async {
    File(p.join(storage.path, '42.jpg')).writeAsBytesSync([1, 2, 3]);
    await tester.pumpWidget(
      buildRow(
        entry,
        const DownloadProgress(
          id: 't1',
          status: DownloadStatus.downloaded,
          progress: 100,
        ),
      ),
    );

    await tester.pump();
    await openMenu(tester);

    expect(find.text(t.downloads.deleteFile), findsOneWidget);
    expect(find.text(t.clear), findsOneWidget);
  });
}
