import 'dart:typed_data';

import 'package:boorusphere/utils/http/platform_client.dart';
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
}
