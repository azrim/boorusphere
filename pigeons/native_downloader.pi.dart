import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/pigeon/native_downloader.pi.dart',
    kotlinOut:
        'android/app/src/main/kotlin/io/chaldeaprjkt/boorusphere/pigeon/NativeDownloader.pi.kt',
    kotlinOptions: KotlinOptions(errorClassName: 'NativeDownloaderException'),
  ),
)
enum NativeDownloadStatus {
  undefined,
  enqueued,
  running,
  complete,
  failed,
  canceled,
  paused,
}

class NativeDownloadTask {
  NativeDownloadTask({
    required this.taskId,
    required this.status,
    required this.progress,
    required this.url,
    required this.savedDir,
    required this.timeCreated,
    this.fileName,
  });

  final String taskId;
  final NativeDownloadStatus status;
  final int progress;
  final String url;
  final String? fileName;
  final String savedDir;
  final int timeCreated;
}

class EnqueueDownloadRequest {
  EnqueueDownloadRequest({
    required this.url,
    required this.savedDir,
    required this.fileName,
    required this.headers,
    required this.showNotification,
    required this.openFileFromNotification,
  });

  final String url;
  final String savedDir;
  final String fileName;
  final Map<String, String> headers;
  final bool showNotification;
  final bool openFileFromNotification;
}

class DownloadNotificationRequest {
  DownloadNotificationRequest({
    required this.id,
    required this.title,
    required this.status,
    required this.progress,
    this.subtitle,
    this.filePath,
  });

  final String id;
  final String title;
  final NativeDownloadStatus status;
  final int progress;
  final String? subtitle;
  final String? filePath;
}

@HostApi()
abstract class NativeDownloader {
  void initialize();

  String? enqueue(EnqueueDownloadRequest request);

  List<NativeDownloadTask> loadTasks();

  List<NativeDownloadTask> loadApkTasks();

  void cancel(String taskId);

  void pause(String taskId);

  String? resume(String taskId);

  String? retry(String taskId);

  void remove(String taskId, bool shouldDeleteContent);

  bool open(String taskId);

  void showNotification(DownloadNotificationRequest request);
}

@FlutterApi()
abstract class NativeDownloaderCallback {
  void onProgress(String taskId, NativeDownloadStatus status, int progress);
}
