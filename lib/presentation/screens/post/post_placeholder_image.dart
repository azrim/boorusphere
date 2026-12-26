import 'dart:math' as math;
import 'dart:ui';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/images.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';

class PostPlaceholderImage extends StatelessWidget {
  const PostPlaceholderImage({
    super.key,
    required this.post,
    required this.shouldBlur,
    this.headers,
  });

  final Post post;
  final bool shouldBlur;
  final Map<String, String>? headers;

  @override
  Widget build(BuildContext context) {
    return PostPreview(
      url: post.previewFile,
      headers: headers,
      shouldBlur: shouldBlur,
      fit: BoxFit.contain,
      maxWidth: (context.mqSize.width * context.mqDpr).ceil(),
      maxHeight: (context.mqSize.height * context.mqDpr).ceil(),
    );
  }
}

/// Shares one bounded decode between the visible image and the blur layer.
/// The codec reads the file's true aspect ratio, even for missing or stale
/// dimensions in a board's metadata.
class PostPreview extends StatelessWidget {
  const PostPreview({
    super.key,
    required this.url,
    required this.headers,
    required this.shouldBlur,
    required this.fit,
    required this.maxWidth,
    required this.maxHeight,
    this.placeholder = const SizedBox.shrink(),
    this.error = const SizedBox.shrink(),
  });

  final String url;
  final Map<String, String>? headers;
  final bool shouldBlur;
  final BoxFit fit;
  final int maxWidth;
  final int maxHeight;
  final Widget placeholder;
  final Widget error;

  static final _blurFilter = ImageFilter.blur(
    sigmaX: 5,
    sigmaY: 5,
    tileMode: TileMode.decal,
  );

  @override
  Widget build(BuildContext context) {
    final provider = ResizeImage(
      CachedNetworkImageProvider(
        url,
        headers: headers,
        minimumGifFrameDuration: kCodecGifFrameDuration,
      ),
      width: math.max(1, maxWidth),
      height: math.max(1, maxHeight),
      policy: ResizeImagePolicy.fit,
    );
    return Image(
      key: ValueKey('preview_${url}_${postHeadersSignature(headers)}'),
      image: provider,
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      frameBuilder: (context, child, frame, synchronous) {
        final image = ImageFiltered(
          enabled: shouldBlur,
          imageFilter: _blurFilter,
          child: child,
        );
        if (synchronous) return image;
        return AnimatedSwitcher(
          duration: context.motionFadeDuration(AppMotion.durationMicro),
          switchInCurve: AppMotion.curveEnter,
          switchOutCurve: AppMotion.curveExit,
          child: frame == null ? placeholder : image,
        );
      },
      errorBuilder: (context, error, stack) => this.error,
    );
  }
}
