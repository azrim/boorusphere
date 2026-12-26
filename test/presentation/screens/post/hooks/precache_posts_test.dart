import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/media_cache/media_cache.dart';
import 'package:boorusphere/presentation/screens/post/hooks/precache_posts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mocktail/mocktail.dart';

class _Cache extends Mock implements MediaCache {}

class _Posts extends ListBase<Post> {
  int reads = 0;

  @override
  int get length => 10000;

  @override
  set length(int value) => throw UnsupportedError('read only');

  @override
  Post operator [](int index) {
    reads++;
    final url = 'https://example.com/$index.jpg';
    return Post(
      id: index,
      serverId: 'test',
      originalFile: url,
      sampleFile: url,
      previewFile: url,
    );
  }

  @override
  void operator []=(int index, Post value) =>
      throw UnsupportedError('read only');
}

void main() {
  testWidgets('only unique nearby posts reserve a pending lookup', (
    tester,
  ) async {
    final cache = _Cache();
    final posts = _Posts();
    final gate = Completer<File?>();
    when(() => cache.lookup(any())).thenAnswer((_) => gate.future);
    late void Function(int, bool) load;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mediaCacheProvider.overrideWithValue(cache)],
        child: HookConsumer(
          builder: (context, ref, child) {
            load = usePrecachePosts(ref, posts);
            return const SizedBox();
          },
        ),
      ),
    );
    load(5000, false);
    load(5000, false);
    expect(posts.reads, 8);
    verify(() => cache.lookup(any())).called(4);
    load(5001, false);
    verify(() => cache.lookup(any())).called(2);
    gate.complete(File('cached.jpg'));
    await tester.pump();
    load(0, false);
    verify(() => cache.lookup(any())).called(2);
    await tester.pump();
  });
}
