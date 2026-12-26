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
  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  void initialize();

  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  String? enqueue(EnqueueDownloadRequest request);

  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  List<NativeDownloadTask> loadTasks();

  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  NativeDownloadTask? loadTask(String taskId);

  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  List<NativeDownloadTask> loadTasksById(List<String> taskIds);

  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  List<NativeDownloadTask> loadApkTasks();

  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  void cancel(String taskId);

  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  void pause(String taskId);

  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  String? resume(String taskId);

  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  String? retry(String taskId);

  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  void remove(String taskId, bool shouldDeleteContent);

  bool open(String taskId);

  void showNotification(DownloadNotificationRequest request);
}

@FlutterApi()
abstract class NativeDownloaderCallback {
  void onProgress(String taskId, NativeDownloadStatus status, int progress);
}
