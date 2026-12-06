import 'package:boorusphere/data/repository/downloads/download_status_mapper.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:boorusphere/pigeon/native_downloader.pi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('downloadStatusOf', () {
    test('enqueued maps to pending', () {
      expect(
        downloadStatusOf(NativeDownloadStatus.enqueued),
        DownloadStatus.pending,
      );
    });

    test('running maps to downloading', () {
      expect(
        downloadStatusOf(NativeDownloadStatus.running),
        DownloadStatus.downloading,
      );
    });

    test('complete maps to downloaded', () {
      expect(
        downloadStatusOf(NativeDownloadStatus.complete),
        DownloadStatus.downloaded,
      );
    });

    test('failed maps to failed', () {
      expect(
        downloadStatusOf(NativeDownloadStatus.failed),
        DownloadStatus.failed,
      );
    });

    test('canceled maps to canceled', () {
      expect(
        downloadStatusOf(NativeDownloadStatus.canceled),
        DownloadStatus.canceled,
      );
    });

    test('paused maps to paused', () {
      expect(
        downloadStatusOf(NativeDownloadStatus.paused),
        DownloadStatus.paused,
      );
    });
  });

  group('DownloadStatus getters', () {
    test('isPending', () {
      expect(DownloadStatus.pending.isPending, isTrue);
      expect(DownloadStatus.downloading.isPending, isFalse);
    });

    test('isDownloading', () {
      expect(DownloadStatus.downloading.isDownloading, isTrue);
    });

    test('isDownloaded', () {
      expect(DownloadStatus.downloaded.isDownloaded, isTrue);
    });

    test('isFailed', () {
      expect(DownloadStatus.failed.isFailed, isTrue);
    });

    test('isCanceled', () {
      expect(DownloadStatus.canceled.isCanceled, isTrue);
    });

    test('isPaused', () {
      expect(DownloadStatus.paused.isPaused, isTrue);
    });

    test('isEmpty', () {
      expect(DownloadStatus.empty.isEmpty, isTrue);
    });
  });
}
