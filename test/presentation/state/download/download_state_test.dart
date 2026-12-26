import 'dart:async';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_entry.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_progress.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/downloads_repo.dart';
import 'package:boorusphere/presentation/provider/data_backup/data_backup.dart';
import 'package:boorusphere/presentation/provider/download/download_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// In-memory [DownloadsRepo] that records the order of its writes and can drop
/// one of them, which is how a process death between two boxes is replayed.
class _FakeDownloadsRepo implements DownloadsRepo {
  _FakeDownloadsRepo(Iterable<DownloadEntry> entries)
    : _entries = {for (final entry in entries) entry.id: entry};

  final Map<String, DownloadEntry> _entries;
  final Map<String, DownloadProgress> _progresses = {};

  /// Labels of the writes that were reached, in order.
  final List<String> writes = [];

  /// 1-based index of the write that never lands.
  int? abortAtWrite;

  /// Optional gate pausing `updateProgress` until released by the test.
  Completer<void>? pauseProgressWrite;

  /// Progress ids whose `updateProgress` throws after passing the gate.
  Set<String> failingProgressIds = {};

  /// Ids [clearEntries] leaves in the box, standing in for the updater APK.
  Set<String> keptOnClear = {};

  Future<void> _write(String label) async {
    writes.add(label);
    if (writes.length == abortAtWrite) {
      throw StateError('process death');
    }
  }

  @override
  Future<void> addEntry(DownloadEntry entry) async {
    await _write('add:${entry.id}');
    _entries[entry.id] = entry;
  }

  @override
  Future<void> removeEntry(String id) async {
    await _write('remove:$id');
    _entries.remove(id);
  }

  @override
  Future<void> updateProgress(DownloadProgress progress) async {
    final gate = pauseProgressWrite;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    await _write('progress:${progress.id}');
    if (failingProgressIds.contains(progress.id)) {
      throw StateError('disk full');
    }
    _progresses[progress.id] = progress;
  }

  @override
  Future<void> removeProgress(String id) async {
    await _write('unprogress:$id');
    _progresses.remove(id);
  }

  @override
  Future<Set<String>> clearEntries() async {
    _entries.removeWhere((id, _) => !keptOnClear.contains(id));
    return keptOnClear;
  }

  @override
  Future<void> clearProgresses() async {
    _progresses.clear();
  }

  void seedProgress(DownloadProgress progress) {
    _progresses[progress.id] = progress;
  }

  bool hasProgress(String id) => _progresses.containsKey(id);

  @override
  Iterable<DownloadEntry> getEntries() => _entries.values;

  @override
  Iterable<DownloadProgress> getProgresses() => _progresses.values;

  @override
  Future<BackupItem> export() => throw UnimplementedError();

  @override
  Future<int?> import(String src) => throw UnimplementedError();

  bool hasEntry(String id) => _entries.containsKey(id);
}

void main() {
  const oldEntry = DownloadEntry(id: 'old', dest: 'a.jpg');

  late _FakeDownloadsRepo repo;
  late ProviderContainer container;

  DownloadEntryState notifier() =>
      container.read(downloadEntryStateProvider.notifier);

  setUp(() {
    repo = _FakeDownloadsRepo([oldEntry]);
    container = ProviderContainer(
      overrides: [downloadsRepoProvider.overrideWithValue(repo)],
    );
  });

  tearDown(() => container.dispose());

  test(
    'percentage updates leave status listeners idle and roll back by id',
    () async {
      const running = DownloadProgress(
        id: 'old',
        status: DownloadStatus.downloading,
      );
      repo.seedProgress(running);
      final changes = <DownloadStatus?>[];
      container.listen(
        downloadStatusesProvider,
        (_, next) => changes.add(next['old']),
      );
      final progress = container.read(downloadProgressStateProvider.notifier);
      await progress.update(running.copyWith(progress: 45));
      expect(container.read(downloadProgressByIdProvider)['old']!.progress, 45);
      await container.pump();
      expect(changes, isEmpty);
      await progress.update(
        running.copyWith(status: DownloadStatus.downloaded),
      );
      await container.pump();
      expect(changes, [DownloadStatus.downloaded]);
      repo.failingProgressIds.add('old');
      await expectLater(progress.update(running), throwsStateError);
      expect(
        container.read(downloadProgressByIdProvider)['old']!.status,
        DownloadStatus.downloaded,
      );
      expect(
        container.read(downloadStatusesProvider)['old'],
        DownloadStatus.downloaded,
      );
    },
  );

  group('DownloadEntryState.add', () {
    test('publishes the record before the box write', () async {
      const entry = DownloadEntry(id: 'new', dest: 'b.jpg');

      final pending = notifier().add(entry);

      // A completion event arriving during the write has to find the entry.
      expect(container.read(downloadEntryStateProvider).map((it) => it.id), [
        'old',
        'new',
      ]);

      await pending;
      expect(repo.hasEntry('new'), isTrue);
    });

    test('a failed write takes the published record back out', () async {
      repo.abortAtWrite = 1;

      await expectLater(
        notifier().add(const DownloadEntry(id: 'new', dest: 'b.jpg')),
        throwsStateError,
      );

      expect(container.read(downloadEntryStateProvider).map((it) => it.id), [
        'old',
      ]);
      expect(repo.hasEntry('new'), isFalse);
    });
  });

  group('DownloadEntryState.remove', () {
    test(
      'drops the record synchronously before the box write completes',
      () async {
        repo.seedProgress(
          const DownloadProgress(id: 'old', status: DownloadStatus.downloaded),
        );

        final pending = notifier().remove('old');
        expect(container.read(downloadEntryStateProvider), isEmpty);

        await pending;
        expect(repo.hasEntry('old'), isFalse);
        expect(repo.hasProgress('old'), isFalse);
      },
    );

    test('rolls back only the failing id when removeEntry throws', () async {
      await repo.addEntry(const DownloadEntry(id: 'other', dest: 'b.jpg'));
      container.invalidate(downloadEntryStateProvider);
      expect(container.read(downloadEntryStateProvider).map((it) => it.id), [
        'old',
        'other',
      ]);

      repo.abortAtWrite = repo.writes.length + 1;
      await expectLater(notifier().remove('old'), throwsStateError);

      expect(
        container.read(downloadEntryStateProvider).map((it) => it.id),
        containsAll(['old', 'other']),
      );
      expect(repo.hasEntry('old'), isTrue);
    });
  });

  group('DownloadEntryState.clear', () {
    test('keeps the progress rows of the entries that stay', () async {
      repo.keptOnClear = {'old'};
      repo.seedProgress(
        const DownloadProgress(id: 'old', status: DownloadStatus.downloaded),
      );
      repo.seedProgress(
        const DownloadProgress(id: 'stale', status: DownloadStatus.downloaded),
      );

      await notifier().clear();

      // The kept entry needs its row; the leftover row of a dropped record
      // would only be an invisible orphan.
      expect(container.read(downloadEntryStateProvider).map((it) => it.id), [
        'old',
      ]);
      expect(repo.hasProgress('old'), isTrue);
      expect(repo.hasProgress('stale'), isFalse);
    });
  });

  group('DownloadEntryState.update', () {
    test('writes the replacement before dropping the old record', () async {
      await notifier().update('old', oldEntry.copyWith(id: 'new'));

      expect(repo.writes, ['add:new', 'remove:old']);
      expect(repo.hasEntry('new'), isTrue);
      expect(repo.hasEntry('old'), isFalse);
      expect(container.read(downloadEntryStateProvider).map((it) => it.id), [
        'new',
      ]);
    });

    test('a death between the writes keeps a record for the new task', () async {
      repo.abortAtWrite = 2;

      await expectLater(
        notifier().update('old', oldEntry.copyWith(id: 'new')),
        throwsStateError,
      );

      // The stale row survives as a duplicate the boot reconciliation settles;
      // the running task never loses its record.
      expect(repo.hasEntry('new'), isTrue);
    });

    test('updating an entry in place keeps it', () async {
      await notifier().update('old', oldEntry.copyWith(dest: 'b.jpg'));

      expect(repo.writes, ['add:old']);
      expect(repo.hasEntry('old'), isTrue);
      expect(container.read(downloadEntryStateProvider).single.dest, 'b.jpg');
    });
  });

  group('DownloadEntriesExt.getByPost', () {
    const post = Post(id: 7, serverId: 'alpha');
    const entries = [
      DownloadEntry(id: 'a', dest: 'a.jpg', post: post),
      DownloadEntry(id: 'b', dest: 'b.jpg', post: post),
    ];

    DownloadEntry pick(Map<String, DownloadProgress> progresses) =>
        entries.getByPost(
          post,
          progressOf: (id) => progresses[id] ?? DownloadProgress.none,
        );

    test('picks the newest row whatever the list order', () {
      final picked = pick({
        'a': const DownloadProgress(
          id: 'a',
          status: DownloadStatus.downloaded,
          timestamp: 30,
        ),
        'b': const DownloadProgress(
          id: 'b',
          status: DownloadStatus.failed,
          timestamp: 10,
        ),
      });

      expect(picked.id, 'a');
    });

    test('picks a running row over a newer settled one', () {
      final picked = pick({
        'a': const DownloadProgress(
          id: 'a',
          status: DownloadStatus.downloaded,
          timestamp: 30,
        ),
        'b': const DownloadProgress(
          id: 'b',
          status: DownloadStatus.downloading,
          timestamp: 10,
        ),
      });

      expect(picked.id, 'b');
    });

    test('ignores rows of another server with the same post id', () {
      final picked = entries.getByPost(
        const Post(id: 7, serverId: 'beta'),
        progressOf: (_) => DownloadProgress.none,
      );

      expect(picked.id, isEmpty);
    });
  });

  group('DownloadProgressState.update', () {
    DownloadProgressState progressNotifier() =>
        container.read(downloadProgressStateProvider.notifier);

    test(
      'publishes status synchronously before the box write so pending fallback does not overwrite a fast worker event',
      () async {
        final gate = Completer<void>();
        repo.pauseProgressWrite = gate;

        final failedWrite = progressNotifier().update(
          const DownloadProgress(
            id: 't1',
            status: DownloadStatus.failed,
            progress: -1,
            timestamp: 100,
          ),
        );

        // Published immediately: checking getById before the Hive write lands
        // must already observe `failed` rather than `empty`.
        final current = container
            .read(downloadProgressStateProvider)
            .getById('t1');
        expect(current.status, DownloadStatus.failed);
        if (current.status.isEmpty) {
          await progressNotifier().update(
            const DownloadProgress(
              id: 't1',
              status: DownloadStatus.pending,
              progress: 0,
              timestamp: 101,
            ),
          );
        }

        gate.complete();
        await failedWrite;

        expect(
          container.read(downloadProgressStateProvider).getById('t1').status,
          DownloadStatus.failed,
        );
        expect(repo.hasProgress('t1'), isTrue);
      },
    );

    test(
      'rolls back only the failing id without discarding concurrent updates to other ids',
      () async {
        repo.seedProgress(
          const DownloadProgress(id: 't1', status: DownloadStatus.downloading),
        );
        container.invalidate(downloadProgressStateProvider);

        final gate = Completer<void>();
        repo.pauseProgressWrite = gate;
        repo.failingProgressIds.add('t1');

        final failingWrite = progressNotifier().update(
          const DownloadProgress(
            id: 't1',
            status: DownloadStatus.downloaded,
            progress: 100,
          ),
        );

        // A concurrent update to another id succeeds while the first write is still in flight.
        repo.pauseProgressWrite = null;
        await progressNotifier().update(
          const DownloadProgress(
            id: 't2',
            status: DownloadStatus.downloading,
            progress: 40,
          ),
        );

        gate.complete();
        await expectLater(failingWrite, throwsStateError);

        final progresses = container.read(downloadProgressStateProvider);
        expect(progresses.getById('t1').status, DownloadStatus.downloading);
        expect(progresses.getById('t2').status, DownloadStatus.downloading);
        expect(progresses.getById('t2').progress, 40);
      },
    );
  });
}
