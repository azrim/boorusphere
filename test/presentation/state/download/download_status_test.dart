import 'package:boorusphere/data/repository/downloads/download_status_mapper.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:boorusphere/pigeon/native_downloader.pi.dart';
import 'package:boorusphere/presentation/screens/downloads/download_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every native status has an app status', () {
    final expected = {
      NativeDownloadStatus.undefined: DownloadStatus.empty,
      NativeDownloadStatus.enqueued: DownloadStatus.pending,
      NativeDownloadStatus.running: DownloadStatus.downloading,
      NativeDownloadStatus.complete: DownloadStatus.downloaded,
      NativeDownloadStatus.failed: DownloadStatus.failed,
      NativeDownloadStatus.canceled: DownloadStatus.canceled,
      NativeDownloadStatus.paused: DownloadStatus.paused,
    };

    for (final status in NativeDownloadStatus.values) {
      expect(downloadStatusOf(status), expected[status], reason: '$status');
    }
  });

  test('a paused task can still land on disk without the app', () {
    expect(isInFlightTask(NativeDownloadStatus.paused), isTrue);
    expect(isInFlightTask(NativeDownloadStatus.complete), isFalse);
    expect(isInFlightTask(NativeDownloadStatus.failed), isFalse);
    expect(isInFlightTask(NativeDownloadStatus.canceled), isFalse);
  });

  test('the paused filter selects only paused rows', () {
    expect(DownloadFilter.paused.toStatus(), DownloadStatus.paused);
    expect(DownloadFilter.downloading.toStatus(), DownloadStatus.downloading);
    expect(DownloadFilter.failed.toStatus(), DownloadStatus.failed);
    expect(DownloadFilter.downloaded.toStatus(), DownloadStatus.downloaded);
    expect(DownloadFilter.none.toStatus(), isNull);
  });
}
