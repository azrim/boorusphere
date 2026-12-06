import 'dart:async';

import 'package:boorusphere/data/repository/downloads/download_status_mapper.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_progress.dart';
import 'package:boorusphere/pigeon/native_downloader.pi.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'downloader_handle.g.dart';

@Riverpod(keepAlive: true)
NativeDownloader nativeDownloader(Ref ref) {
  return NativeDownloader();
}

@Riverpod(keepAlive: true)
DownloaderHandle downloaderHandle(Ref ref) {
  final handle = DownloaderHandle();
  ref.onDispose(handle.dispose);
  return handle;
}

class DownloaderHandle implements NativeDownloaderCallback {
  DownloaderHandle() {
    NativeDownloaderCallback.setUp(this);
  }

  final _controller = StreamController<DownloadProgress>.broadcast();
  StreamSubscription<DownloadProgress>? _subscription;

  void listen(void Function(DownloadProgress progress) onUpdate) {
    if (_subscription != null) return;
    _subscription = _controller.stream.listen(onUpdate);
  }

  @override
  void onProgress(String taskId, NativeDownloadStatus status, int progress) {
    if (_controller.isClosed) return;
    final mappedStatus = downloadStatusOf(status);
    final normalizedProgress = (progress < 0 || progress > 100)
        ? (mappedStatus.isDownloaded ? 100 : -1)
        : progress;
    _controller.add(
      DownloadProgress(
        id: taskId,
        status: mappedStatus,
        progress: normalizedProgress,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  void dispose() {
    NativeDownloaderCallback.setUp(null);
    unawaited(_subscription?.cancel());
    _subscription = null;
    unawaited(_controller.close());
  }
}
