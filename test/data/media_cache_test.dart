import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:boorusphere/data/repository/media_cache/media_cache.dart';
import 'package:boorusphere/presentation/provider/cache.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:dio/dio.dart';
// The `FileInfo` the cache manager returns wraps the package's own `File`
// type; `LocalFileSystem` is how a real path becomes one in a test.
// ignore: depend_on_referenced_packages
import 'package:file/local.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// A stub of the image store the network image widget writes through: the
/// files it holds live in a map, keyed the way [MediaCache.adoptFromImageCache]
/// asks for them.
class _FakeImageCacheManager implements BaseCacheManager {
  final files = <String, File>{};
  final removed = <String>[];
  var emptied = 0;
  var disposed = 0;

  // One instance is enough for the run; a const one keeps the lint quiet
  // without changing what the stub hands back.
  static const _fs = LocalFileSystem();

  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) async {
    final file = files[key];
    if (file == null) return null;
    return FileInfo(
      // The interface type the package works with; in practice the manager
      // hands the real file out wrapped like this too.
      _fs.file(file.path),
      FileSource.Cache,
      DateTime.now().add(const Duration(days: 1)),
      key,
    );
  }

  @override
  Future<void> removeFile(String key) async {
    removed.add(key);
    files.remove(key);
  }

  @override
  Future<void> emptyCache() async {
    emptied++;
  }

  @override
  Future<void> dispose() async {
    disposed++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers every request with the body [respond] builds and records the
/// options it was asked with.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.respond);

  final ResponseBody Function(RequestOptions options) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

/// MP4 bytes: the `ftyp` box the media check expects at offset 4, padded to
/// [size] so an eviction test can reason about exact lengths.
Uint8List _mp4({int size = 1024}) {
  final bytes = Uint8List(size);
  bytes.setRange(0, 12, const [
    0x00,
    0x00,
    0x00,
    0x20,
    0x66,
    0x74,
    0x79,
    0x70,
    0x69,
    0x73,
    0x6F,
    0x6D,
  ]);
  return bytes;
}

ResponseBody _video(Uint8List bytes) {
  return ResponseBody.fromBytes(
    bytes,
    200,
    headers: {
      Headers.contentTypeHeader: ['video/mp4'],
      Headers.contentLengthHeader: ['${bytes.length}'],
    },
  );
}

Dio _dio(HttpClientAdapter adapter) {
  return Dio()..httpClientAdapter = adapter;
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('media_cache_test_');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  MediaCache buildCache(
    Dio dio, {
    int maxBytes = MediaCache.defaultMaxBytes,
    DateTime Function()? now,
  }) {
    final cache = MediaCache(
      client: dio,
      directory: () async => dir,
      maxBytes: maxBytes,
      now: now,
    );
    addTearDown(cache.dispose);
    return cache;
  }

  File cachedFile(String url) {
    return File(p.join(dir.path, '${MediaCache.keyFor(url)}.mp4'));
  }

  test('downloads the video once and serves it from disk afterwards', () async {
    final bytes = _mp4();
    final adapter = _FakeAdapter((_) => _video(bytes));
    final cache = buildCache(_dio(adapter));
    const url = 'https://cdn.test/file/1.mp4?token=abc';

    final file = await cache.cache(url, {'referer': 'https://booru.test/1'});

    expect(file, isNotNull);
    expect(file!.readAsBytesSync(), bytes);
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.headers['referer'], 'https://booru.test/1');

    final again = await cache.cache(url, {});
    expect(again!.path, file.path);
    expect(adapter.requests, hasLength(1), reason: 'the second call is a hit');
  });

  test('a truncated file is dropped and reported as a miss', () async {
    const url = 'https://cdn.test/file/1.mp4';
    final adapter = _FakeAdapter((_) => _video(_mp4()));
    final cache = buildCache(_dio(adapter));

    final file = await cache.cache(url, {});
    expect(file, isNotNull);
    file!.writeAsBytesSync(const [1, 2, 3]);

    expect(await cache.lookup(url), isNull);
    expect(file.existsSync(), isFalse);
    expect((await cache.stats()).bytes, 0);
    expect((await cache.stats()).count, 0);
  });

  test('rejects the markup page a hotlink-protected server returns', () async {
    final adapter = _FakeAdapter(
      (_) => ResponseBody.fromString(
        '<html><body>hotlink denied</body></html>',
        200,
        headers: {
          Headers.contentTypeHeader: ['text/html'],
          Headers.contentLengthHeader: ['40'],
        },
      ),
    );
    final cache = buildCache(_dio(adapter));

    final file = await cache.cache('https://cdn.test/file/1.mp4', {});

    expect(file, isNull);
    final names = dir
        .listSync()
        .whereType<File>()
        .map((it) => p.basename(it.path))
        .toList();
    expect(names, ['index.json']);
    expect((await cache.stats()).bytes, 0);
  });

  test('does not keep a response larger than the whole cache', () async {
    final adapter = _FakeAdapter((_) => _video(_mp4()));
    final cache = buildCache(_dio(adapter), maxBytes: 512);

    final file = await cache.cache('https://cdn.test/file/1.mp4', {});

    expect(file, isNull);
    expect((await cache.stats()).bytes, 0);
  });

  test(
    'evicts the least recently used video, not the one just replayed',
    () async {
      const a = 'https://cdn.test/file/a.mp4';
      const b = 'https://cdn.test/file/b.mp4';
      const c = 'https://cdn.test/file/c.mp4';
      var clock = DateTime(2026);

      final adapter = _FakeAdapter((options) => _video(_mp4()));
      final cache = buildCache(_dio(adapter), maxBytes: 2500, now: () => clock);

      await cache.cache(a, {});
      clock = clock.add(const Duration(minutes: 1));
      await cache.cache(b, {});
      clock = clock.add(const Duration(minutes: 1));
      expect(await cache.lookup(a), isNotNull, reason: 'a is replayed now');
      clock = clock.add(const Duration(minutes: 1));
      await cache.cache(c, {});

      expect(await cache.lookup(a), isNotNull);
      expect(await cache.lookup(b), isNull);
      expect(await cache.lookup(c), isNotNull);
      expect(cachedFile(b).existsSync(), isFalse);
      expect(adapter.requests, hasLength(3), reason: 'the replay stays local');
    },
  );

  test(
    'lowering the limit evicts the least recently used right away',
    () async {
      const a = 'https://cdn.test/file/a.mp4';
      const b = 'https://cdn.test/file/b.mp4';
      var clock = DateTime(2026);

      final adapter = _FakeAdapter((options) => _video(_mp4()));
      final cache = buildCache(_dio(adapter), maxBytes: 2500, now: () => clock);

      await cache.cache(a, {});
      clock = clock.add(const Duration(minutes: 1));
      await cache.cache(b, {});
      expect((await cache.stats()).count, 2);

      await cache.applyMaxBytes(1024);

      expect(cache.maxBytes, 1024);
      final stats = await cache.stats();
      expect(stats.bytes, 1024);
      expect(stats.count, 1);
      expect(await cache.lookup(a), isNull);
      expect(await cache.lookup(b), isNotNull);
      expect(cachedFile(a).existsSync(), isFalse);
    },
  );

  test('a second instance reads the index of the first', () async {
    const url = 'https://cdn.test/file/1.mp4';
    final first = buildCache(_dio(_FakeAdapter((_) => _video(_mp4()))));
    final file = await first.cache(url, {});
    expect(file, isNotNull);

    final offline = _FakeAdapter(
      (_) => throw StateError('the cache should not reach the network'),
    );
    final second = buildCache(_dio(offline));

    final reopened = await second.lookup(url);

    expect(reopened, isNotNull);
    expect(reopened!.path, file!.path);
    expect(offline.requests, isEmpty);
  });

  test('clear removes every stored video and the recorded size', () async {
    const first = 'https://cdn.test/file/a.mp4';
    const second = 'https://cdn.test/file/b.mp4';
    final adapter = _FakeAdapter((_) => _video(_mp4()));
    final cache = buildCache(_dio(adapter));

    await cache.cache(first, {});
    await cache.cache(second, {});
    final stored = await cache.stats();
    expect(stored.bytes, 2048);
    expect(stored.count, 2);

    await cache.clear();

    expect((await cache.stats()).bytes, 0);
    expect((await cache.stats()).count, 0);
    expect(cachedFile(first).existsSync(), isFalse);
    expect(cachedFile(second).existsSync(), isFalse);
  });

  test('rejects a body that stops before its declared length', () async {
    final bytes = _mp4();
    final adapter = _FakeAdapter(
      // The head alone would pass as media; the length it was promised is
      // what marks the transfer as short.
      (_) => ResponseBody(
        Stream.value(Uint8List.sublistView(bytes, 0, 12)),
        200,
        headers: {
          Headers.contentTypeHeader: ['video/mp4'],
          Headers.contentLengthHeader: ['${bytes.length}'],
        },
      ),
    );
    final cache = buildCache(_dio(adapter));

    final file = await cache.cache('https://cdn.test/file/1.mp4', {});

    expect(file, isNull);
    expect((await cache.stats()).count, 0);
    expect(dir.listSync().whereType<File>().map((it) => p.basename(it.path)), [
      'index.json',
    ]);
  });

  test(
    'remove drops the stored copy so the next call downloads again',
    () async {
      const url = 'https://cdn.test/file/1.mp4';
      final adapter = _FakeAdapter((_) => _video(_mp4()));
      final cache = buildCache(_dio(adapter));

      final file = await cache.cache(url, {});
      expect(file, isNotNull);

      await cache.remove(url);

      expect(file!.existsSync(), isFalse);
      expect(await cache.lookup(url), isNull);
      expect((await cache.stats()).count, 0);

      final again = await cache.cache(url, {});
      expect(again, isNotNull);
      expect(adapter.requests, hasLength(2));
    },
  );

  test('cancel stops a transfer that has not finished', () async {
    const url = 'https://cdn.test/file/1.mp4';
    final body = StreamController<Uint8List>();
    final requestStarted = Completer<void>();
    final adapter = _FakeAdapter((_) {
      requestStarted.complete();
      return ResponseBody(
        body.stream,
        200,
        headers: {
          Headers.contentTypeHeader: ['video/mp4'],
          Headers.contentLengthHeader: ['1024'],
        },
      );
    });
    final cache = buildCache(_dio(adapter));

    final pending = cache.cache(url, {});
    await requestStarted.future;
    body.add(Uint8List.sublistView(_mp4(), 0, 512));
    await Future<void>.delayed(Duration.zero);

    cache.cancel(url);
    body.add(Uint8List.sublistView(_mp4(), 512, 1024));
    await body.close();

    expect(await pending, isNull);
    expect(dir.listSync().whereType<File>().map((it) => p.basename(it.path)), [
      'index.json',
    ]);
    expect((await cache.stats()).count, 0);
  });

  test('a cancelled transfer leaves the file of a newer one alone', () async {
    const url = 'https://cdn.test/file/1.mp4';
    final bytes = _mp4();
    final bodies = <StreamController<Uint8List>>[];
    final started = [Completer<void>(), Completer<void>()];
    var requestIndex = 0;
    final adapter = _FakeAdapter((_) {
      final index = requestIndex++;
      final body = StreamController<Uint8List>();
      bodies.add(body);
      started[index].complete();
      return ResponseBody(
        body.stream,
        200,
        headers: {
          Headers.contentTypeHeader: ['video/mp4'],
          Headers.contentLengthHeader: ['1024'],
        },
      );
    });
    final cache = buildCache(_dio(adapter));

    final first = cache.cache(url, {});
    await started[0].future;
    bodies[0].add(Uint8List.sublistView(bytes, 0, 512));
    await Future<void>.delayed(Duration.zero);
    cache.cancel(url);

    final second = cache.cache(url, {});
    await started[1].future;
    bodies[1].add(Uint8List.sublistView(bytes, 0, 512));
    await Future<void>.delayed(Duration.zero);

    // The cancelled transfer drains only now: its cleanup must not delete the
    // partial the newer transfer is still writing.
    bodies[0].add(Uint8List.sublistView(bytes, 512, 1024));
    await bodies[0].close();
    expect(await first, isNull);

    bodies[1].add(Uint8List.sublistView(bytes, 512, 1024));
    await bodies[1].close();

    final stored = await second;
    expect(stored, isNotNull);
    expect(stored!.readAsBytesSync(), bytes);
    expect(await cache.lookup(url), isNotNull);
    expect((await cache.stats()).count, 1);
  });

  test('clear stops a transfer that is still running', () async {
    const url = 'https://cdn.test/file/1.mp4';
    final body = StreamController<Uint8List>();
    final requestStarted = Completer<void>();
    final adapter = _FakeAdapter((_) {
      requestStarted.complete();
      return ResponseBody(
        body.stream,
        200,
        headers: {
          Headers.contentTypeHeader: ['video/mp4'],
          Headers.contentLengthHeader: ['1024'],
        },
      );
    });
    final cache = buildCache(_dio(adapter));

    final pending = cache.cache(url, {});
    await requestStarted.future;
    body.add(Uint8List.sublistView(_mp4(), 0, 512));
    await Future<void>.delayed(Duration.zero);

    await cache.clear();
    body.add(Uint8List.sublistView(_mp4(), 512, 1024));
    await body.close();

    expect(await pending, isNull);
    expect(dir.listSync().whereType<File>(), isEmpty);
    expect((await cache.stats()).count, 0);
  });

  test('clear cancels a cache call still waiting on lookup', () async {
    const url = 'https://cdn.test/file/1.mp4';
    final dirReady = Completer<Directory>();
    final adapter = _FakeAdapter((_) => _video(_mp4()));
    final cache = MediaCache(
      client: _dio(adapter),
      directory: () => dirReady.future,
    );

    final pending = cache.cache(url, {});
    final cleared = cache.clear();
    dirReady.complete(dir);

    await cleared;
    expect(await pending, isNull);
    expect(adapter.requests, isEmpty);
    expect(dir.listSync().whereType<File>(), isEmpty);
    expect((await cache.stats()).count, 0);
  });

  test(
    'remove cancels a cache call waiting on lookup and lets the next call fetch again',
    () async {
      const url = 'https://cdn.test/file/1.mp4';
      final dirReady = Completer<Directory>();
      final adapter = _FakeAdapter((_) => _video(_mp4()));
      final cache = MediaCache(
        client: _dio(adapter),
        directory: () => dirReady.future,
      );

      final first = cache.cache(url, {});
      final removed = cache.remove(url);
      dirReady.complete(dir);

      await removed;
      expect(await first, isNull);
      expect(adapter.requests, isEmpty);

      final second = await cache.cache(url, {});
      expect(second, isNotNull);
      expect(adapter.requests, hasLength(1));
      expect((await cache.stats()).count, 1);
    },
  );

  test('a ghost row in the index cannot evict the live videos', () async {
    const a = 'https://cdn.test/file/a.mp4';
    const b = 'https://cdn.test/file/b.mp4';
    var clock = DateTime(2026);
    final adapter = _FakeAdapter((_) => _video(_mp4()));
    final first = buildCache(_dio(adapter), maxBytes: 2500, now: () => clock);

    await first.cache(a, {});
    clock = clock.add(const Duration(minutes: 1));
    await first.cache(b, {});

    // A crash can leave a row whose file never landed. It must not weigh on
    // the budget when the index is read back, or it pushes a live video out.
    final index = File(p.join(dir.path, 'index.json'));
    final raw = jsonDecode(index.readAsStringSync()) as Map<String, dynamic>;
    final entries = raw['entries'] as Map<String, dynamic>;
    entries['deadbeef'] = {
      'url': 'https://cdn.test/file/gone.mp4',
      'file': 'deadbeef.mp4',
      'size': 5000,
      'used': clock.millisecondsSinceEpoch,
    };
    index.writeAsStringSync(jsonEncode(raw));

    final second = buildCache(_dio(adapter), maxBytes: 2500, now: () => clock);
    final stats = await second.stats();

    expect(stats.count, 2);
    expect(stats.bytes, 2048);
    expect(await second.lookup(a), isNotNull);
    expect(await second.lookup(b), isNotNull);
    expect(cachedFile(a).existsSync(), isTrue);
    expect(cachedFile(b).existsSync(), isTrue);
  });

  test('stats drops a short file and deletes it', () async {
    const url = 'https://cdn.test/file/1.mp4';
    final adapter = _FakeAdapter((_) => _video(_mp4()));
    final cache = buildCache(_dio(adapter));

    final file = await cache.cache(url, {});
    expect(file, isNotNull);
    file!.writeAsBytesSync(const [1, 2, 3]);

    final stats = await cache.stats();

    expect(stats.bytes, 0);
    expect(stats.count, 0);
    expect(file.existsSync(), isFalse);
  });

  Uint8List jpeg({int size = 64}) {
    final bytes = Uint8List(size);
    bytes.setRange(0, 3, const [0xFF, 0xD8, 0xFF]);
    return bytes;
  }

  ResponseBody image(Uint8List bytes, {String contentType = 'image/jpeg'}) {
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentTypeHeader: [contentType],
        Headers.contentLengthHeader: ['${bytes.length}'],
      },
    );
  }

  test('keeps a JPEG and names it after the URL extension', () async {
    final bytes = jpeg();
    final adapter = _FakeAdapter((_) => image(bytes));
    final cache = buildCache(_dio(adapter));
    const url = 'https://cdn.test/file/1.jpg?token=abc';

    final file = await cache.cache(url, {});

    expect(file, isNotNull);
    expect(file!.readAsBytesSync(), bytes);
    expect(p.extension(file.path), '.jpg');
    final stats = await cache.stats();
    expect(stats.count, 1);
    expect(stats.bytes, bytes.length);
  });

  test(
    'falls back to the content type when the URL names no extension',
    () async {
      final bytes = jpeg();
      var contentType = 'image/png';
      final adapter = _FakeAdapter(
        (_) => image(bytes, contentType: contentType),
      );
      final cache = buildCache(_dio(adapter));
      const url = 'https://cdn.test/file?id=1';

      final file = await cache.cache(url, {});

      expect(file, isNotNull);
      expect(p.extension(file!.path), '.png');

      contentType = 'image/webp';
      final webp = await cache.cache('https://cdn.test/file?id=2', {});
      expect(p.extension(webp!.path), '.webp');
    },
  );

  test('a stored image survives a reopen and counts once', () async {
    const url = 'https://cdn.test/file/1.jpg';
    final first = buildCache(_dio(_FakeAdapter((_) => image(jpeg()))));
    final stored = await first.cache(url, {});
    expect(stored, isNotNull);

    final offline = _FakeAdapter(
      (_) => throw StateError('the cache should not reach the network'),
    );
    final second = buildCache(_dio(offline));

    final reopened = await second.lookup(url);

    expect(reopened, isNotNull);
    expect(reopened!.path, stored!.path);
    expect(offline.requests, isEmpty);
  });

  group('adopt', () {
    test('moves a foreign file into the cache and replays it', () async {
      const url = 'https://cdn.test/file/1.jpg';
      final adapter = _FakeAdapter(
        (_) => throw StateError('the cache should not reach the network'),
      );
      final cache = buildCache(_dio(adapter));

      // The image cache's own layout: a file with its real bytes somewhere
      // else on disk.
      final foreignDir = await Directory.systemTemp.createTemp(
        'media_cache_adopt_',
      );
      addTearDown(() => foreignDir.delete(recursive: true));
      final foreign = File(p.join(foreignDir.path, 'cached.jpg'));
      await foreign.writeAsBytes(jpeg(), flush: true);

      final adopted = await cache.adopt(foreign, url);

      expect(adopted, isNotNull);
      expect(p.basename(adopted!.path), '${MediaCache.keyFor(url)}.jpg');
      expect(adopted.readAsBytesSync(), jpeg());
      // A move: the source is gone, so no store keeps a second copy.
      expect(foreign.existsSync(), isFalse);
      // The answer is served locally from now on. `dart:io`'s `File` has no
      // value equality, so the paths are what the comparison reads.
      final replayed = await cache.lookup(url);
      expect(replayed!.path, adopted.path);
      expect(adapter.requests, isEmpty);
    });

    test('keeps the source bytes intact whichever way the move goes', () async {
      const url = 'https://cdn.test/file/2.jpg';
      final cache = buildCache(_dio(_FakeAdapter((_) => image(jpeg()))));

      final foreignDir = await Directory.systemTemp.createTemp(
        'media_cache_adopt_',
      );
      addTearDown(() => foreignDir.delete(recursive: true));
      final foreign = File(p.join(foreignDir.path, 'cached.jpg'));
      await foreign.writeAsBytes(jpeg(), flush: true);

      // Both directories sit on one volume, so the rename path runs here;
      // the copy path behind it is what a cross-volume adopt would take and
      // is not reachable with two temp directories on the same drive. What
      // this asserts is the end state either way: the bytes are readable at
      // the adopted path.
      final copied = await cache.adopt(foreign, url);
      expect(copied, isNotNull);
      expect(copied!.readAsBytesSync(), jpeg());
    });

    test('refuses a file that is not media', () async {
      const url = 'https://cdn.test/file/3.jpg';
      final cache = buildCache(_dio(_FakeAdapter((_) => image(jpeg()))));

      final foreignDir = await Directory.systemTemp.createTemp(
        'media_cache_adopt_',
      );
      addTearDown(() => foreignDir.delete(recursive: true));
      final foreign = File(p.join(foreignDir.path, 'cached.jpg'));
      // The HTML page a hotlink-protected server hands back.
      await foreign.writeAsString('<html><body>denied</body></html>');

      expect(await cache.adopt(foreign, url), isNull);
      expect(foreign.existsSync(), isTrue, reason: 'the source stays put');
      expect((await cache.stats()).count, 0);
    });

    test('refuses a file larger than the budget', () async {
      const url = 'https://cdn.test/file/4.mp4';
      final cache = buildCache(
        _dio(_FakeAdapter((_) => image(jpeg()))),
        maxBytes: 1024,
      );

      final foreignDir = await Directory.systemTemp.createTemp(
        'media_cache_adopt_',
      );
      addTearDown(() => foreignDir.delete(recursive: true));
      final foreign = File(p.join(foreignDir.path, 'cached.mp4'));
      await foreign.writeAsBytes(_mp4(size: 2048), flush: true);

      final adopted = await cache.adopt(foreign, url);
      expect(adopted, isNull);
      expect(foreign.existsSync(), isTrue);
    });

    test('keeps the entry a finished transfer recorded', () async {
      const url = 'https://cdn.test/file/5.jpg';
      final cache = buildCache(_dio(_FakeAdapter((_) => image(jpeg()))));
      final transferred = await cache.cache(url, {});
      expect(transferred, isNotNull);

      final foreignDir = await Directory.systemTemp.createTemp(
        'media_cache_adopt_',
      );
      addTearDown(() => foreignDir.delete(recursive: true));
      final foreign = File(p.join(foreignDir.path, 'cached.jpg'));
      await foreign.writeAsBytes(jpeg(), flush: true);

      final adopted = await cache.adopt(foreign, url);

      // The transfer won: the adopt answers the recorded file and the
      // foreign copy is not pulled in on top of it.
      expect(adopted!.path, transferred!.path);
      expect((await cache.stats()).count, 1);
    });

    test(
      'adopt winning over an in-flight jpeg download leaves one file and no orphan',
      () async {
        const url = 'https://cdn.test/file/1.jpeg';
        final body = StreamController<Uint8List>();
        final requestStarted = Completer<void>();
        final adapter = _FakeAdapter((_) {
          requestStarted.complete();
          return ResponseBody(
            body.stream,
            200,
            headers: {
              Headers.contentTypeHeader: ['image/jpeg'],
              Headers.contentLengthHeader: ['64'],
            },
          );
        });
        final cache = buildCache(_dio(adapter));

        final pending = cache.cache(url, {});
        await requestStarted.future;
        body.add(Uint8List.sublistView(jpeg(), 0, 32));
        await Future<void>.delayed(Duration.zero);

        final foreignDir = await Directory.systemTemp.createTemp(
          'media_cache_adopt_',
        );
        addTearDown(() => foreignDir.delete(recursive: true));
        final foreign = File(p.join(foreignDir.path, 'cached.jpg'));
        await foreign.writeAsBytes(jpeg(), flush: true);

        final adopted = await cache.adopt(foreign, url);
        expect(adopted, isNotNull);

        body.add(Uint8List.sublistView(jpeg(), 32, 64));
        await body.close();
        await pending;

        final names =
            dir
                .listSync()
                .whereType<File>()
                .map((it) => p.basename(it.path))
                .toList()
              ..sort();
        expect(names, ['${MediaCache.keyFor(url)}.jpg', 'index.json']);
        expect((await cache.stats()).count, 1);
      },
    );

    test('adoptFromImageCache moves what the image cache holds', () async {
      const url = 'https://cdn.test/file/6.jpg';
      final cache = buildCache(_dio(_FakeAdapter((_) => image(jpeg()))));

      final foreignDir = await Directory.systemTemp.createTemp(
        'media_cache_adopt_',
      );
      addTearDown(() => foreignDir.delete(recursive: true));
      final foreign = File(p.join(foreignDir.path, 'cached.jpg'));
      await foreign.writeAsBytes(jpeg(), flush: true);

      final manager = _FakeImageCacheManager();
      manager.files[url] = foreign;
      final previous = MediaCache.imageCacheManager;
      MediaCache.imageCacheManager = manager;
      addTearDown(() => MediaCache.imageCacheManager = previous);

      final adopted = await cache.adoptFromImageCache(url);

      expect(adopted, isNotNull);
      expect((await cache.stats()).count, 1);
      // The move emptied the image cache's row for the URL. The file in the
      // map is the one the adopt was handed; the row is what went away, and
      // the real manager drops it with the moved file.
      expect(manager.removed, [url]);
    });

    test('adoptFromImageCache answers nothing without a manager', () async {
      final cache = buildCache(_dio(_FakeAdapter((_) => image(jpeg()))));
      final previous = MediaCache.imageCacheManager;
      MediaCache.imageCacheManager = null;
      addTearDown(() => MediaCache.imageCacheManager = previous);

      expect(
        await cache.adoptFromImageCache('https://cdn.test/file/7.jpg'),
        isNull,
      );
    });
  });

  test('a budget from an older setting lands inside the published range', () {
    const mb = 1024 * 1024;
    // Values already inside the range pass through untouched; only the ones
    // outside it move.
    expect(MediaCache.budgetFrom(100 * mb), 256 * mb);
    expect(MediaCache.budgetFrom(300 * mb), 300 * mb);
    expect(MediaCache.budgetFrom(500 * mb), 500 * mb);
    expect(MediaCache.budgetFrom(2048 * mb), 2048 * mb);
    expect(MediaCache.budgetFrom(4096 * mb), 2048 * mb);
  });

  group('discardLegacyImageCache', () {
    test('deletes the stores older builds wrote, files and index alike, '
        'and nothing else', () async {
      final root = await Directory.systemTemp.createTemp('legacy_cache_');
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final temp = Directory(p.join(root.path, 'cache'))..createSync();
      final support = Directory(p.join(root.path, 'files'))..createSync();
      final databases = Directory(p.join(root.path, 'databases'))..createSync();

      final leftovers = <FileSystemEntity>[];
      for (final key in ['libCachedImageData', 'boorusphere_cache']) {
        final files = Directory(p.join(temp.path, key))..createSync();
        File(
          p.join(files.path, 'orphan.bin'),
        ).writeAsBytesSync(const [1, 2, 3, 4], flush: true);
        leftovers
          ..add(files)
          ..add(
            File(p.join(databases.path, '$key.db'))..writeAsStringSync('db'),
          )
          ..add(
            File(p.join(databases.path, '$key.db-journal'))
              ..writeAsStringSync('journal'),
          )
          ..add(
            File(p.join(support.path, '$key.json'))..writeAsStringSync('{}'),
          );
      }
      final current = Directory(p.join(temp.path, 'cached_network_image_ce'))
        ..createSync();
      final unrelated = File(p.join(databases.path, 'other.db'))
        ..writeAsStringSync('db');

      Future<void> discard() => discardLegacyImageCache(
        temporaryDirectory: () async => temp,
        supportDirectory: () async => support,
      );

      await discard();

      for (final entity in leftovers) {
        expect(entity.existsSync(), isFalse, reason: entity.path);
      }
      expect(current.existsSync(), isTrue);
      expect(unrelated.existsSync(), isTrue);

      // A later boot finds nothing left and changes nothing.
      await discard();
      expect(current.existsSync(), isTrue);
    });
  });

  group('MediaCache performance, events and encoding', () {
    test('sends Accept-Encoding: identity and accepts gzipped media', () async {
      final bytes = _mp4(size: 1024);
      final adapter = _FakeAdapter(
        (_) => ResponseBody.fromBytes(
          bytes,
          200,
          headers: {
            Headers.contentTypeHeader: ['video/mp4'],
            Headers.contentEncodingHeader: ['gzip'],
            Headers.contentLengthHeader: ['512'],
          },
        ),
      );
      final cache = buildCache(_dio(adapter));
      const url = 'https://cdn.test/file/gzipped.mp4';

      final stored = await cache.cache(url, {});

      expect(stored, isNotNull);
      expect(stored!.lengthSync(), 1024);
      expect(adapter.requests.single.headers['accept-encoding'], 'identity');
    });

    test('emits URLs on onStored when cached or adopted', () async {
      final adapter = _FakeAdapter((_) => _video(_mp4()));
      final cache = buildCache(_dio(adapter));
      final stored = <String>[];
      final sub = cache.onStored.listen(stored.add);
      addTearDown(sub.cancel);

      const videoUrl = 'https://cdn.test/file/streamed.mp4';
      await cache.cache(videoUrl, {});

      final foreign = File(p.join(dir.path, 'foreign.mp4'))
        ..writeAsBytesSync(_mp4(size: 512), flush: true);
      const adoptedUrl = 'https://cdn.test/file/adopted.mp4';
      await cache.adopt(foreign, adoptedUrl);

      await Future<void>.delayed(Duration.zero);
      expect(stored, containsAll([videoUrl, adoptedUrl]));
    });

    test(
      'lookup updates LRU in memory without rewriting index synchronously',
      () async {
        var tick = 1000;
        final adapter = _FakeAdapter((_) => _video(_mp4()));
        final cache = buildCache(
          _dio(adapter),
          now: () => DateTime.fromMillisecondsSinceEpoch(tick += 100),
        );
        const url = 'https://cdn.test/file/touch.mp4';

        await cache.cache(url, {});
        final indexFile = File(p.join(dir.path, 'index.json'));
        final before = indexFile.readAsStringSync();

        final hit = await cache.lookup(url);
        expect(hit, isNotNull);
        // Immediate read of index.json is still identical until debounced flush.
        expect(indexFile.readAsStringSync(), before);

        // stats() flushes dirty LRU state so reopen sees the updated timestamp.
        await cache.stats();
        final after = indexFile.readAsStringSync();
        expect(after, isNot(before));
      },
    );
  });
}
