import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/images.dart';
import 'package:boorusphere/utils/extensions/string.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';

class Favicon extends StatelessWidget {
  const Favicon({
    super.key,
    required this.url,
    this.size,
    this.iconSize,
    this.shape,
  });

  final String url;
  final double? size;
  final double? iconSize;
  final BoxShape? shape;

  String get faviconUrl {
    final uri = url.toUri();
    if (!uri.hasAuthority) return '';
    if (!uri.isScheme('http') && !uri.isScheme('https')) return '';
    return '${uri.origin}/favicon.ico';
  }

  @override
  Widget build(BuildContext context) {
    final fallbackWidget = Icon(
      Icons.public,
      size: iconSize ?? context.iconTheme.size,
    );
    return SizedBox(
      width: size ?? context.iconTheme.size,
      height: size ?? context.iconTheme.size,
      child: Center(
        child: faviconUrl.isNotEmpty
            ? CachedNetworkImage(
                imageUrl: faviconUrl,
                width: iconSize ?? context.iconTheme.size,
                height: iconSize ?? context.iconTheme.size,
                // A favicon is a 32 px chip; never keep a larger decode for it.
                memCacheWidth:
                    ((iconSize ?? context.iconTheme.size ?? 24) * context.mqDpr)
                        .round(),
                fit: BoxFit.contain,
                imageBuilder: shape == null
                    ? null
                    : (context, provider) => Container(
                        decoration: BoxDecoration(
                          shape: shape!,
                          image: DecorationImage(
                            image: provider,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                placeholder: (context, _) => fallbackWidget,
                errorBuilder: (context, _, __) => fallbackWidget,
                // A cache hit still shows the placeholder while the bytes decode.
                disablePlaceholderOnCacheHit: false,
                minimumGifFrameDuration: kCodecGifFrameDuration,
              )
            : fallbackWidget,
      ),
    );
  }
}
