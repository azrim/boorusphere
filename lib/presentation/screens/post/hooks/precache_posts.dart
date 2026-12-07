import 'dart:async';

import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:collection/collection.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

void Function(int index, bool loadOriginal) usePrecachePosts(
  WidgetRef ref,
  Iterable<Post> posts, {
  int range = 2,
}) {
  return use(_PrecachePostsHook(ref, posts, range));
}

typedef _Precacher = void Function(int, bool);

class _PrecachePostsHook extends Hook<_Precacher> {
  const _PrecachePostsHook(this.ref, this.posts, this.range);

  final WidgetRef ref;
  final Iterable<Post> posts;
  final int range;

  @override
  HookState<_Precacher, _PrecachePostsHook> createState() {
    return _PrecachePostsState();
  }
}

class _PrecachePostsState extends HookState<_Precacher, _PrecachePostsHook> {
  _PrecachePostsState();

  final _inFlight = <String>{};

  Future<void> _precacheImagePost(Post post, bool og) async {
    if (!(post.content.isPhoto || post.content.isGif) || !context.mounted) {
      return;
    }
    final url = og ? post.originalFile : post.content.url;
    if (url.isEmpty || _inFlight.contains(url)) return;

    final mediaCache = hook.ref.read(mediaCacheProvider);
    try {
      final cached = await mediaCache
          .lookup(url)
          .timeout(const Duration(seconds: 2));
      if (cached != null) return;
    } on Object catch (_) {}

    if (!context.mounted) return;
    _inFlight.add(url);
    try {
      try {
        final adopted = await mediaCache
            .adoptFromImageCache(url)
            .timeout(const Duration(seconds: 2));
        if (adopted != null) return;
      } on Object catch (_) {}

      if (!context.mounted) return;
      final headers = hook.ref.read(
        postHeadersFactoryProvider(postHeadersKeyOf(post, mediaUrl: url)),
      );
      final manager = CachedNetworkImageProvider.defaultCacheManager;
      final stream = manager is ImageCacheManager
          ? manager.getImageFile(url, headers: headers)
          : manager.getFileStream(url, headers: headers);
      var completed = false;
      await for (final event in stream) {
        if (!context.mounted) break;
        if (event is FileInfo) {
          completed = true;
        }
      }
      if (completed && context.mounted) {
        await mediaCache.adoptFromImageCache(url);
      }
    } on Object catch (_) {
    } finally {
      _inFlight.remove(url);
    }
  }

  Iterable<Post> _postsInRange(int curr, int range) {
    final prev = hook.posts.whereIndexed((index, element) {
      return index < curr && index >= curr - range;
    });

    final next = hook.posts.whereIndexed((index, element) {
      return index > curr && index <= curr + range;
    });

    return {...prev, ...next};
  }

  void _precachePosts(int i, bool showOG) {
    if (!context.mounted) return;
    for (final post in _postsInRange(i, hook.range)) {
      unawaited(_precacheImagePost(post, showOG));
    }
  }

  @override
  _Precacher build(BuildContext context) => _precachePosts;

  @override
  String get debugLabel => 'usePrecachePosts';
}
