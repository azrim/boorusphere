import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:boorusphere/pigeon/native_downloader.pi.dart';

/// Whether the native worker still holds the task, so its file can still land
/// on disk without the app being alive to record it.
bool isInFlightTask(NativeDownloadStatus status) {
  return status == NativeDownloadStatus.enqueued ||
      status == NativeDownloadStatus.running ||
      status == NativeDownloadStatus.paused;
}

/// The app's status for a native task status.
DownloadStatus downloadStatusOf(NativeDownloadStatus status) {
  return switch (status) {
    NativeDownloadStatus.undefined => DownloadStatus.empty,
    NativeDownloadStatus.enqueued => DownloadStatus.pending,
    NativeDownloadStatus.running => DownloadStatus.downloading,
    NativeDownloadStatus.complete => DownloadStatus.downloaded,
    NativeDownloadStatus.failed => DownloadStatus.failed,
    NativeDownloadStatus.canceled => DownloadStatus.canceled,
    NativeDownloadStatus.paused => DownloadStatus.paused,
  };
}
