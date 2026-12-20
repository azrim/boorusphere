import 'dart:ui';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/images.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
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

  static final _blurFilter = ImageFilter.blur(
    sigmaX: 5,
    sigmaY: 5,
    tileMode: TileMode.decal,
  );

  @override
  Widget build(BuildContext context) {
    // The placeholder is drawn full-bleed, so the screen bounds the decode:
    // a booru preview decoded at source resolution costs megabytes for an
    // image that can never be shown larger than the viewport. Both sides are
    // given, so they follow the post's ratio inside the screen; a decode asked
    // for at the screen's ratio would stretch a preview larger than the
    // screen. No disk size is asked for: the timeline already stored this
    // preview as served, and a sized disk read would decode it twice more and
    // store a PNG copy beside it.
    final screenWidth = context.mqSize.width * context.mqDpr;
    final screenHeight = context.mqSize.height * context.mqDpr;
    final ratio = post.aspectRatio;
    final fitsWidth = ratio >= screenWidth / screenHeight;
    final cacheWidth = (fitsWidth ? screenWidth : screenHeight * ratio).round();
    final cacheHeight = (fitsWidth ? screenWidth / ratio : screenHeight)
        .round();

    return CachedNetworkImage(
      key: ValueKey(
        'placeholder_${post.previewFile}_${postHeadersSignature(headers)}',
      ),
      imageUrl: post.previewFile,
      httpHeaders: headers,
      fit: BoxFit.contain,
      memCacheWidth: cacheWidth,
      memCacheHeight: cacheHeight,
      imageBuilder: shouldBlur
          ? (context, provider) => ImageFiltered(
              imageFilter: _blurFilter,
              child: Image(
                image: provider,
                fit: BoxFit.contain,
                width: double.infinity,
                height: double.infinity,
              ),
            )
          : null,
      placeholder: (context, _) => const SizedBox.shrink(),
      errorBuilder: (context, _, __) => const SizedBox.shrink(),
      // A cache hit still shows the placeholder while the bytes decode.
      disablePlaceholderOnCacheHit: false,
      minimumGifFrameDuration: kCodecGifFrameDuration,
    );
  }
}
