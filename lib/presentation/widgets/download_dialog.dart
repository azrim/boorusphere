import 'dart:async';

import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/batch_download_provider.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/provider/download/downloader.dart';
import 'package:boorusphere/presentation/provider/post_selection_provider.dart';
import 'package:boorusphere/presentation/provider/settings/download_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/entity/download_quality.dart';
import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:boorusphere/presentation/utils/entity/pixel_size.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/images.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/presentation/widgets/permissions.dart';
import 'package:boorusphere/presentation/widgets/sheet_row.dart';
import 'package:boorusphere/presentation/widgets/sheet_shell.dart';
import 'package:boorusphere/utils/extensions/string.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

class DownloaderDialog extends HookConsumerWidget {
  const DownloaderDialog({
    super.key,
    required this.post,
    this.onItemClick,
    this.replacingId,
  });

  final Post post;
  final Function(String type)? onItemClick;
  final String? replacingId;

  IconData _getFileIcon(String url) {
    if (url.mimeType.startsWith('video')) {
      return Icons.video_library;
    } else if (url.mimeType.startsWith('image')) {
      if (url.fileExt.toLowerCase() == 'gif') {
        return Icons.gif_box;
      }
      return Icons.photo;
    } else {
      return Icons.file_present;
    }
  }

  Future<void> _download(
    BuildContext context,
    WidgetRef ref,
    String type,
    String url,
  ) async {
    // Resolved before the permission prompt: the reader can be disposed while
    // it is open, and a read after that throws.
    final downloader = ref.read(downloaderProvider);
    // The permission only gates the completion notice, so a denial must not
    // block the download.
    await checkNotificationPermission(context);
    final taskId = await downloader.download(
      post,
      url: url,
      replacingId: replacingId,
    );
    if (taskId != null) {
      onItemClick?.call(type);
    }
    if (context.mounted) {
      context.navigator.pop(taskId != null);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mediaCache = ref.watch(mediaCacheProvider);
    final headers = ref.watch(
      postHeadersFactoryProvider(
        postHeadersKeyOf(post, mediaUrl: post.sampleFile),
      ),
    );
    // A sample without its pixel size is probed once and kept: rebuilding the
    // future per build would restart the read and blank the row.
    final sampleSize = useMemoized<Future<PixelSize>>(() {
      if ((post.content.isPhoto || post.content.isGif) &&
          !post.sampleSize.hasPixels) {
        return resolveCachedPixelSize(
          mediaCache: mediaCache,
          url: post.sampleFile,
          headers: headers,
        );
      }
      return Future.value(post.sampleSize);
    }, [headers, mediaCache, post]);

    return FutureBuilder<PixelSize>(
      future: sampleSize,
      builder: (context, snapshot) {
        final size = snapshot.data ?? post.sampleSize;
        return SheetShell(
          title: context.t.downloads.title,
          child: SingleChildScrollView(
            child: SheetPanel(
              children: [
                if (post.sampleFile.isNotEmpty)
                  SheetRow(
                    title: context.t.fileSample,
                    detail: '$size, ${post.sampleFile.fileExt}',
                    leading: Icon(_getFileIcon(post.sampleFile)),
                    onTap: () =>
                        _download(context, ref, 'sample', post.sampleFile),
                  ),
                SheetRow(
                  title: context.t.fileOg,
                  detail:
                      '${post.originalSize.toString()}, '
                      '${post.originalFile.fileExt}',
                  leading: Icon(_getFileIcon(post.originalFile)),
                  onTap: () =>
                      _download(context, ref, 'original', post.originalFile),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Whether a download started: `null` when the reader closed the picker
  /// without choosing, `false` when the download could not be started at all.
  static Future<bool?> show(
    BuildContext context,
    WidgetRef ref,
    Post post, {
    Function(String type)? onItemClick,
    String? replacingId,
  }) async {
    // Resolved before the first await: the caller's element can be disposed
    // while a sheet or a permission prompt is open, and a read after that
    // throws instead of starting the download.
    final downloader = ref.read(downloaderProvider);
    final quality = ref.read(
      downloadSettingStateProvider.select((it) => it.quality),
    );

    if (quality == DownloadQuality.ask) {
      final started = await showSheet<bool>(
        context: context,
        builder: (_) => DownloaderDialog(
          post: post,
          onItemClick: onItemClick,
          replacingId: replacingId,
        ),
      );

      return started;
    }

    // The permission only gates the completion notice, so a denial must not
    // block the download.
    await checkNotificationPermission(context);

    final isSample = quality == DownloadQuality.sample;
    final taskId = await downloader.download(
      post,
      // Engines without a sample report an empty URL, so the original is the
      // only downloadable file there.
      url: isSample && post.sampleFile.isNotEmpty
          ? post.sampleFile
          : post.originalFile,
      replacingId: replacingId,
    );
    if (taskId == null) return false;

    // The previous record is only dropped once the replacement is running, so
    // a failed start leaves it in place.
    onItemClick?.call(isSample ? 'sample' : 'original');
    return true;
  }
}

Future<bool> checkNotificationPermission(BuildContext context) async {
  final isGranted = await Permission.notification.isGranted;
  if (isGranted) {
    return true;
  }
  if (!context.mounted) return false;

  final settings = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(settingsRepoProvider);
  // A refusal is the reader's answer: prompting again on every download
  // turns one denial into a dialog per file. The way back is offered once,
  // and granting the permission in settings clears the check on the next
  // download.
  if (settings.get(Setting.downloadsNotifyRefused, or: false)) {
    return false;
  }

  final status = await Permission.notification.request();
  if (status.isGranted) {
    return true;
  }
  await settings.put(Setting.downloadsNotifyRefused, true);
  if (context.mounted) {
    await showSystemAppSettingsDialog(
      context: context,
      title: context.t.downloads.notifyRefusedTitle,
      reason: context.t.downloads.notifyRefused,
      icon: Icons.notifications_off_outlined,
    );
  }
  return false;
}

/// Saves [posts] at the quality the settings ask for, reports the outcome as
/// a toast, and clears the selection once a run lands.
///
/// Every surface with a batch action bar runs the same conversation: the
/// permission check, the quality pick and the two toasts do not differ
/// between the feed and the library that collected the selection.
Future<void> runBatchDownload(
  BuildContext context,
  WidgetRef ref, {
  required List<Post> posts,
  required ValueNotifier<BatchDownloadProgress?> progress,
}) async {
  if (progress.value != null) return;
  if (posts.isEmpty) return;

  final quality = ref.read(downloadSettingStateProvider).quality;
  final imageUrls = posts
      .map((post) => batchSourceUrlOf(post, quality))
      .where((url) => url.isNotEmpty)
      .toList();
  if (imageUrls.isEmpty) return;

  // The bar carries the status: mark active before the permission prompt
  // gap so double-taps cannot queue two concurrent batches.
  progress.value = (done: 0, total: imageUrls.length, fraction: 0);

  final BatchDownloadResult result;
  try {
    // The permission only gates the completion notice, so a denial must not
    // block the batch.
    await checkNotificationPermission(context);
    if (!context.mounted) return;

    result = await BatchDownloadProvider.download(
      imageUrls,
      storage: ref.read(sharedStorageHandleProvider),
      ref: ref,
      posts: posts,
      // The batch can outlive this page when the reader leaves, so the
      // write checks that the notifier still has an owner before touching
      // it.
      onProgress: (value) {
        if (context.mounted) progress.value = value;
      },
    );
  } finally {
    if (context.mounted) progress.value = null;
  }

  if (!context.mounted) return;
  if (result.success) {
    ref.read(postSelectionProvider.notifier).clear();
    // The count comes from the batch, not from the request: a URL that
    // answered with something other than media was dropped, and the message
    // reports what reached the disk.
    showToast(context, context.t.batch.downloadedFiles(n: result.savedCount));
  } else {
    showToast(context, context.t.batch.failed);
  }
}
