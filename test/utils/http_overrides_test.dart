import 'dart:async';
import 'dart:io';

import 'package:boorusphere/presentation/provider/download/downloader.dart';
import 'package:boorusphere/utils/http/base.dart';
import 'package:boorusphere/utils/http/overrides.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BaseHttpClient & CustomHttpOverrides', () {
    test(
      'forwards connectionTimeout, maxConnectionsPerHost, and userAgent',
      () {
        final inner = HttpClient();
        final wrapped = CustomHttpOverrides(
          cookieJar: CookieJar(),
        ).createHttpClient(null);

        try {
          wrapped.connectionTimeout = const Duration(seconds: 7);
          wrapped.maxConnectionsPerHost = 11;
          wrapped.userAgent = 'BoorusphereTest/1.0';

          final base = wrapped as BaseHttpClient;
          expect(base.client.connectionTimeout, const Duration(seconds: 7));
          expect(base.client.maxConnectionsPerHost, 11);
          expect(base.client.userAgent, 'BoorusphereTest/1.0');
          expect(wrapped.connectionTimeout, const Duration(seconds: 7));
          expect(wrapped.maxConnectionsPerHost, 11);
          expect(wrapped.userAgent, 'BoorusphereTest/1.0');
        } finally {
          wrapped.close(force: true);
          inner.close(force: true);
        }
      },
    );

    test(
      'injects CookieJar cookies on headUrl and merges caller cookies',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        String? capturedCookie;
        server.listen((req) async {
          capturedCookie = req.headers.value(HttpHeaders.cookieHeader);
          req.response.statusCode = HttpStatus.ok;
          req.response.headers.set(HttpHeaders.contentTypeHeader, 'image/jpeg');
          req.response.headers.set(HttpHeaders.contentLengthHeader, '4096');
          await req.response.close();
        });

        final uri = Uri.parse('http://127.0.0.1:${server.port}/media.jpg');
        final jar = CookieJar();
        await jar.saveFromResponse(uri, [Cookie('session', 'jar_tok')]);

        final client = CustomHttpOverrides(
          cookieJar: jar,
        ).createHttpClient(null);
        try {
          final size = await probeRemoteFileSize(client, uri, {
            HttpHeaders.cookieHeader: 'cf_clearance=solved',
          }, head: true);
          expect(size, 4096);
          expect(capturedCookie, contains('session=jar_tok'));
          expect(capturedCookie, contains('cf_clearance=solved'));
        } finally {
          client.close(force: true);
        }
      },
    );
  });

  group('probeRemoteFileSize', () {
    test('returns length for 200 OK media responses', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set(HttpHeaders.contentTypeHeader, 'image/png');
        req.response.headers.set(HttpHeaders.contentLengthHeader, '2048');
        await req.response.close();
      });

      final client = HttpClient();
      try {
        final uri = Uri.parse('http://127.0.0.1:${server.port}/img.png');
        expect(await probeRemoteFileSize(client, uri, {}, head: true), 2048);
      } finally {
        client.close(force: true);
      }
    });

    test('returns null for 200 OK markup responses', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set(
          HttpHeaders.contentTypeHeader,
          'text/html; charset=utf-8',
        );
        req.response.headers.set(HttpHeaders.contentLengthHeader, '512');
        await req.response.close();
      });

      final client = HttpClient();
      try {
        final uri = Uri.parse('http://127.0.0.1:${server.port}/challenge.jpg');
        expect(await probeRemoteFileSize(client, uri, {}, head: true), isNull);
      } finally {
        client.close(force: true);
      }
    });

    test('returns null for 200 OK compressed responses', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set(HttpHeaders.contentTypeHeader, 'image/jpeg');
        req.response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
        req.response.headers.set(HttpHeaders.contentLengthHeader, '800');
        await req.response.close();
      });

      final client = HttpClient();
      try {
        final uri = Uri.parse('http://127.0.0.1:${server.port}/compressed.jpg');
        expect(await probeRemoteFileSize(client, uri, {}, head: true), isNull);
      } finally {
        client.close(force: true);
      }
    });

    test('parses total size from 206 Partial Content Content-Range', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        req.response.statusCode = HttpStatus.partialContent;
        req.response.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
        req.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes 0-0/8192',
        );
        req.response.add([0]);
        await req.response.close();
      });

      final client = HttpClient();
      try {
        final uri = Uri.parse('http://127.0.0.1:${server.port}/clip.mp4');
        expect(await probeRemoteFileSize(client, uri, {}, head: false), 8192);
      } finally {
        client.close(force: true);
      }
    });

    test('bounds unresponsive sockets to the configured timeout', () async {
      final socketServer = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final accepted = <Socket>[];
      final sub = socketServer.listen(accepted.add);
      addTearDown(() async {
        await sub.cancel();
        for (final s in accepted) {
          s.destroy();
        }
        await socketServer.close();
      });

      final client = HttpClient();
      try {
        final uri = Uri.parse('http://127.0.0.1:${socketServer.port}/hang.jpg');
        await expectLater(
          probeRemoteFileSize(
            client,
            uri,
            {},
            head: true,
            timeout: const Duration(milliseconds: 150),
          ),
          throwsA(isA<TimeoutException>()),
        );
      } finally {
        client.close(force: true);
      }
    });
  });
}
