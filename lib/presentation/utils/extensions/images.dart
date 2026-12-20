import 'dart:async';

import 'package:boorusphere/data/repository/media_cache/media_cache.dart';
import 'package:boorusphere/presentation/utils/entity/pixel_size.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/widgets.dart';

/// The floor a network image puts under an animated frame of 10 ms or less.
///
/// Zero keeps the timing the codec reports: such a frame lasts one display
/// frame, as it always has here, rather than the 100 ms browsers stretch it
/// to. It is part of the image provider's key, so every widget and provider —
/// and an eviction, which must name the same key — passes it.
const kCodecGifFrameDuration = Duration.zero;

/// Resolves pixel dimensions of [url] from [mediaCache] when available,
/// falling back to [CachedNetworkImageProvider].
Future<PixelSize> resolveCachedPixelSize({
  required MediaCache mediaCache,
  required String url,
  required Map<String, String> headers,
}) async {
  try {
    final cached = await mediaCache
        .lookup(url)
        .timeout(const Duration(seconds: 2));
    if (cached != null) {
      return await FileImage(cached).resolvePixelSize();
    }
  } on Object catch (_) {
    // Fall through to the network provider when the local file cannot decode.
  }
  return CachedNetworkImageProvider(
    url,
    headers: headers,
    minimumGifFrameDuration: kCodecGifFrameDuration,
  ).resolvePixelSize();
}

extension ImageProviderExt<T> on ImageProvider {
  /// Pixel dimensions of the image behind this provider.
  ///
  /// The read decodes the image at its stored size, which is larger than any
  /// row draws, so the result leaves the image cache as soon as the size is
  /// known and the caller keeps only the two numbers.
  Future<PixelSize> resolvePixelSize() {
    final completer = Completer<PixelSize>();
    final resolver = resolve(const ImageConfiguration());
    final listener = ImageStreamListener(
      (image, synchronousCall) {
        completer.complete(
          PixelSize(width: image.image.width, height: image.image.height),
        );
      },
      // A read that fails would otherwise keep the completer pending, and the
      // eviction below would never run.
      onError: completer.completeError,
    );
    resolver.addListener(listener);
    return completer.future.whenComplete(() async {
      resolver.removeListener(listener);
      await evict();
    });
  }
}
