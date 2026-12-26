import 'dart:async';

import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

void Function(int index, bool loadOriginal) usePrecachePosts(
  WidgetRef ref,
  List<Post> posts, {
  int range = 2,
}) {
  return use(_PrecachePostsHook(ref, posts, range));
}

typedef _Precacher = void Function(int, bool);

class _PrecachePostsHook extends Hook<_Precacher> {
  const _PrecachePostsHook(this.ref, this.posts, this.range);

  final WidgetRef ref;
  final List<Post> posts;
  final int range;

  @override
  HookState<_Precacher, _PrecachePostsHook> createState() {
    return _PrecachePostsState();
  }
}

class _PrecachePostsState extends HookState<_Precacher, _PrecachePostsHook> {
  _PrecachePostsState();

  final _inFlight = <String>{};

  final _wanted = <String>{};

  Future<void> _precacheImagePost(Post post, String url) async {
    if (!_inFlight.add(url)) return;
    try {
      final mediaCache = hook.ref.read(mediaCacheProvider);
      try {
        final cached = await mediaCache
            .lookup(url)
            .timeout(const Duration(seconds: 2));
        if (cached != null) return;
      } on Object catch (_) {}

      if (!context.mounted || !_wanted.contains(url)) return;
      try {
        final adopted = await mediaCache
            .adoptFromImageCache(url)
            .timeout(const Duration(seconds: 2));
        if (adopted != null) return;
      } on Object catch (_) {}

      if (!context.mounted || !_wanted.contains(url)) return;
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

  void _precachePosts(int i, bool showOG) {
    if (!context.mounted) return;
    final posts = hook.posts;
    _wanted.clear();

    void enqueue(int index) {
      if (index < 0 || index >= posts.length) return;
      final post = posts[index];
      final content = post.content;
      if (!content.isPhoto && !content.isGif) return;
      final url = showOG ? post.originalFile : content.url;
      if (url.isEmpty || !_wanted.add(url)) return;
      unawaited(_precacheImagePost(post, url));
    }

    // The active page owns its own request. Give both immediate neighbours
    // priority and ignore outstanding lookups that fell outside this window.
    for (var step = 1; step <= hook.range; step++) {
      enqueue(i + step);
      enqueue(i - step);
    }
  }

  @override
  _Precacher build(BuildContext context) => _precachePosts;

  @override
  String get debugLabel => 'usePrecachePosts';
}
