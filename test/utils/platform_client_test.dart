import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:boorusphere/data/repository/booru/parser/danbooru_json_parser.dart';
import 'package:boorusphere/data/repository/booru/utils/booru_scanner.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/utils/http/overrides.dart';
import 'package:boorusphere/utils/http/platform_client.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

class _RecordingAdapter implements HttpClientAdapter {
  final requests = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    return ResponseBody.fromString('ok', 200);
  }

  @override
  void close({bool force = false}) {}
}

class _RecordingClient extends http.BaseClient {
  final requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    return http.StreamedResponse(Stream.value('ok'.codeUnits), 200);
  }
}

class _CookieRedirectingClient extends http.BaseClient {
  _CookieRedirectingClient({
    this.location = '/next',
    this.cookie = 'session=ready; Path=/',
  });

  final String location;
  final String? cookie;
  final requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    if (requests.length == 1) {
      return http.StreamedResponse(
        const Stream.empty(),
        302,
        headers: {
          'location': location,
          if (cookie != null) 'set-cookie': cookie!,
        },
      );
    }
    return http.StreamedResponse(Stream.value('ok'.codeUnits), 200);
  }
}

class _RedirectSequenceClient extends http.BaseClient {
  _RedirectSequenceClient(this.redirects);

  final List<Map<String, String>> redirects;
  final requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    final index = requests.length - 1;
    return http.StreamedResponse(
      const Stream.empty(),
      index < redirects.length ? 302 : 200,
      headers: index < redirects.length ? redirects[index] : {},
    );
  }
}

const _onePost =
    '[{"id":1,"file_url":"https://img.test/1.jpg",'
    '"preview_file_url":"https://img.test/1-preview.jpg",'
    '"tag_string":"cat","image_width":100,"image_height":100,"rating":"g"}]';

/// What the Cronet client answers with after following redirects: the final
/// hop's body, and that hop's address in [url].
class _UrlResponse extends http.StreamedResponse
    implements http.BaseResponseWithUrl {
  _UrlResponse(
    super.stream,
    super.statusCode, {
    required this.url,
    super.headers,
  });

  @override
  final Uri url;
}

/// Answers every request as if `a.test` had redirected it to `www.a.test`.
class _RedirectingClient extends http.BaseClient {
  final requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    final answeredFrom = request.url.replace(host: 'www.a.test');
    final String body;
    final String type;
    switch (answeredFrom.path) {
      case '/posts.json':
        body = _onePost;
        type = 'application/json';
      case '/posts/100':
        body = '<html><head><title>Post #100</title></head></html>';
        type = 'text/html';
      default:
        return _UrlResponse(const Stream.empty(), 404, url: answeredFrom);
    }
    return _UrlResponse(
      Stream.value(utf8.encode(body)),
      200,
      url: answeredFrom,
      headers: {'content-type': type, 'set-cookie': 'sid=1; Path=/'},
    );
  }
}

void main() {
  group('SchemeRoutingAdapter', () {
    test('sends plain http through the plain adapter', () async {
      final secure = _RecordingAdapter();
      final plain = _RecordingAdapter();
      final dio = Dio()
        ..httpClientAdapter = SchemeRoutingAdapter(
          secure: secure,
          plain: plain,
        );

      await dio.get<String>('http://192.168.1.2:8080/posts.json');
      await dio.get<String>('https://a.test/posts.json');

      expect(plain.requests.map((it) => it.toString()), [
        'http://192.168.1.2:8080/posts.json',
      ]);
      expect(secure.requests.map((it) => it.toString()), [
        'https://a.test/posts.json',
      ]);
    });
  });

  group('SchemeRoutingClient', () {
    test('sends plain http through the plain client', () async {
      final secure = _RecordingClient();
      final plain = _RecordingClient();
      final client = SchemeRoutingClient(secure: secure, plain: plain);

      await client.get(Uri.parse('http://img.test/1.jpg'));
      await client.get(Uri.parse('https://img.test/2.jpg'));

      expect(plain.requests.map((it) => it.url.path), ['/1.jpg']);
      expect(secure.requests.map((it) => it.url.path), ['/2.jpg']);
    });
  });

  group('CronetDioAdapter', () {
    test('keeps an explicit clearance over an older jar cookie', () async {
      final inner = _CookieRedirectingClient(cookie: null);
      final jar = CookieJar();
      await jar.saveFromResponse(Uri.parse('https://a.test/'), [
        Cookie('cf_clearance', 'old'),
      ]);
      await CookieRedirectClient(inner, jar).get(
        Uri.parse('https://a.test/start'),
        headers: {'cookie': 'cf_clearance=fresh'},
      );
      expect(inner.requests.last.headers['cookie'], 'cf_clearance=fresh');
    });

    test('a redirect can replace an explicit cookie', () async {
      final inner = _CookieRedirectingClient(
        cookie: 'cf_clearance=newer; Path=/',
      );
      final jar = CookieJar();
      await jar.saveFromResponse(Uri.parse('https://a.test/'), [
        Cookie('cf_clearance', 'old'),
      ]);
      await CookieRedirectClient(inner, jar).get(
        Uri.parse('https://a.test/start'),
        headers: {'cookie': 'cf_clearance=fresh'},
      );
      expect(inner.requests.last.headers['cookie'], 'cf_clearance=newer');
    });

    test('an expired redirect cookie removes the explicit override', () async {
      final inner = _CookieRedirectingClient(
        cookie: 'cf_clearance=; Max-Age=0; Path=/',
      );
      final jar = CookieJar();
      await jar.saveFromResponse(Uri.parse('https://a.test/'), [
        Cookie('cf_clearance', 'old')..path = '/',
      ]);
      await CookieRedirectClient(inner, jar).get(
        Uri.parse('https://a.test/start'),
        headers: {'cookie': 'cf_clearance=fresh'},
      );
      expect(inner.requests.last.headers['cookie'], isNull);
    });

    test(
      'does not restore explicit cookies after leaving their origin',
      () async {
        final inner = _RedirectSequenceClient([
          {'location': 'https://b.test/next'},
          {'location': 'https://a.test/finish'},
        ]);
        await CookieRedirectClient(inner, CookieJar()).get(
          Uri.parse('https://a.test/start'),
          headers: {'cookie': 'private=secret'},
        );
        expect(inner.requests[1].headers['cookie'], isNull);
        expect(inner.requests[2].headers['cookie'], isNull);
      },
    );

    test(
      'an unrelated cookie path does not replace an explicit cookie',
      () async {
        final inner = _CookieRedirectingClient(
          cookie: 'cf_clearance=unrelated; Path=/other',
        );
        final jar = CookieJar();
        await jar.saveFromResponse(Uri.parse('https://a.test/'), [
          Cookie('cf_clearance', 'old'),
        ]);
        await CookieRedirectClient(inner, jar).get(
          Uri.parse('https://a.test/start'),
          headers: {'cookie': 'cf_clearance=fresh'},
        );
        expect(inner.requests.last.headers['cookie'], 'cf_clearance=fresh');
      },
    );
    test('saves redirect cookies before following the next hop', () async {
      final inner = _CookieRedirectingClient();
      final jar = CookieJar();
      final client = CookieRedirectClient(inner, jar);
      await client.get(Uri.parse('https://a.test/start'));
      expect(inner.requests, hasLength(2));
      expect(inner.requests.last.headers['cookie'], 'session=ready');
      expect(
        (await jar.loadForRequest(
          Uri.parse('https://a.test/next'),
        )).single.value,
        'ready',
      );
    });
    test('drops credentials across origins and loads target cookies', () async {
      final inner = _CookieRedirectingClient(location: 'https://b.test/next');
      final jar = CookieJar();
      await jar.saveFromResponse(Uri.parse('https://b.test/'), [
        Cookie('target', 'yes'),
      ]);
      final client = CookieRedirectClient(inner, jar);
      await client.get(
        Uri.parse('https://a.test/start'),
        headers: {'Authorization': 'secret', 'Cookie': 'private=secret'},
      );
      expect(inner.requests.last.headers['authorization'], isNull);
      expect(inner.requests.last.headers['cookie'], 'target=yes');
    });
    test(
      'reports the address a redirected request was answered from',
      () async {
        final dio = Dio()
          ..httpClientAdapter = CronetDioAdapter(_RedirectingClient());

        final res = await dio.get<String>('https://a.test/posts.json');

        expect(res.data, contains('"id":1'));
        expect(res.redirects, hasLength(1));
        expect(res.realUri.toString(), 'https://www.a.test/posts.json');
      },
    );

    test(
      'reports no redirect when the request was answered in place',
      () async {
        final dio = Dio()
          ..httpClientAdapter = CronetDioAdapter(_RecordingClient());

        final res = await dio.get<String>('https://a.test/posts.json');

        expect(res.data, 'ok');
        expect(res.redirects, isEmpty);
        expect(res.realUri.toString(), 'https://a.test/posts.json');
      },
    );

    test('passes the request headers and redirect policy on', () async {
      final client = _RecordingClient();
      final dio = Dio()..httpClientAdapter = CronetDioAdapter(client);

      await dio.get<String>(
        'https://a.test/posts.json',
        options: Options(
          headers: {
            'Authorization': 'Basic eDp5',
            'X-List': ['a', 'b'],
          },
          followRedirects: false,
        ),
      );

      final sent = client.requests.single;
      expect(sent.headers['authorization'], 'Basic eDp5');
      expect(sent.headers['x-list'], 'a, b');
      expect(sent.followRedirects, isFalse);
    });

    test('a scan stores the origin that answered', () async {
      final dio = Dio()
        ..httpClientAdapter = CronetDioAdapter(_RedirectingClient());

      final result = await BooruScanner(
        parsers: [DanbooruJsonParser()],
        client: dio,
      ).scan(const Server(homepage: 'https://a.test'));

      expect(result.searchParserId, DanbooruJsonParser().id);
      expect(result.apiAddress, 'https://www.a.test');
      expect(result.homepage, 'https://www.a.test');
    });

    test('a cancel aborts the request', () async {
      final client = _HangingClient();
      final dio = Dio()..httpClientAdapter = CronetDioAdapter(client);
      final cancel = CancelToken();

      final pending = dio.get<String>(
        'https://a.test/posts.json',
        cancelToken: cancel,
      );
      await client.sent.future.timeout(const Duration(seconds: 1));
      cancel.cancel();

      await expectLater(
        pending,
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
      await client.aborted.future.timeout(const Duration(seconds: 1));
    });
  });

  group('JarCookieClient', () {
    test('sends cookies set by an image redirect', () async {
      final jar = CookieJar();
      final inner = _CookieRedirectingClient();
      final client = JarCookieClient(inner, cookieJar: () => jar);
      await client.get(Uri.parse('https://img.test/start.jpg'));
      expect(inner.requests.last.headers['cookie'], 'session=ready');
      expect(
        (await jar.loadForRequest(
          Uri.parse('https://img.test/next'),
        )).single.value,
        'ready',
      );
    });
    Future<CookieJar> jarWith(String host, List<Cookie> cookies) async {
      final jar = CookieJar();
      await jar.saveFromResponse(Uri.parse('https://$host/'), cookies);
      return jar;
    }

    test('adds the jar cookies for the image host', () async {
      final jar = await jarWith('img.test', [Cookie('sid', 'jar')]);
      final inner = _RecordingClient();

      await JarCookieClient(
        inner,
        cookieJar: () => jar,
      ).get(Uri.parse('https://img.test/1.jpg'));

      expect(inner.requests.single.headers['cookie'], 'sid=jar');
    });

    test('keeps the cookie the request carries over the jar one', () async {
      final jar = await jarWith('img.test', [
        Cookie('cf_clearance', 'old'),
        Cookie('sid', 'jar'),
      ]);
      final inner = _RecordingClient();

      await JarCookieClient(inner, cookieJar: () => jar).get(
        Uri.parse('https://img.test/1.jpg'),
        headers: {'Cookie': 'cf_clearance=browser'},
      );

      expect(
        inner.requests.single.headers['cookie'],
        'cf_clearance=browser; sid=jar',
      );
    });

    test('reads the jar of the installed http overrides', () async {
      final jar = await jarWith('img.test', [Cookie('sid', 'jar')]);
      final inner = _RecordingClient();

      await HttpOverrides.runWithHttpOverrides(
        () => JarCookieClient(inner).get(Uri.parse('https://img.test/1.jpg')),
        CustomHttpOverrides(cookieJar: jar),
      );

      expect(inner.requests.single.headers['cookie'], 'sid=jar');
    });

    test('sends no cookie for another host', () async {
      final jar = await jarWith('a.test', [Cookie('sid', 'jar')]);
      final inner = _RecordingClient();

      await JarCookieClient(
        inner,
        cookieJar: () => jar,
      ).get(Uri.parse('https://img.test/1.jpg'));

      expect(inner.requests.single.headers.containsKey('cookie'), isFalse);
    });
  });
}

/// Never answers; records when the request's abort trigger fires.
class _HangingClient extends http.BaseClient {
  final sent = Completer<void>();
  final aborted = Completer<void>();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request case http.Abortable(:final abortTrigger?)) {
      unawaited(
        abortTrigger.whenComplete(() {
          if (!aborted.isCompleted) aborted.complete();
        }),
      );
    }
    sent.complete();
    return Completer<http.StreamedResponse>().future;
  }
}
