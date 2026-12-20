import 'dart:io';
import 'dart:typed_data';

import 'package:boorusphere/utils/logger.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:http/http.dart' as http;
import 'package:native_dio_adapter/native_dio_adapter.dart';

/// The Chromium network stack the app's HTTPS requests go through.
///
/// The API client and the image cache share it, so they share one connection
/// pool: HTTP/2 carries the many thumbnails a page asks one CDN for over a
/// single connection, and HTTP/3 and Brotli come with it. Null where Cronet
/// cannot run — off Android, or on a device whose Cronet providers are all
/// disabled, such as one without Google Play services — and the callers then
/// use the dart:io client.
///
/// Cronet keeps no cookie store of its own, so the cookie headers the app
/// builds reach the server unchanged, and a redirect to another origin drops
/// them the way dart:io does. Names are resolved by the system resolver rather
/// than Cronet's own, so the device's Private DNS still applies: a reader on a
/// network that hijacks DNS depends on it to reach the boards at all.
///
/// Cronet enforces Android's cleartext policy, which refuses every plain HTTP
/// host for this app, so `http://` requests go through dart:io instead (see
/// [SchemeRoutingAdapter]): a board served over plain HTTP on a home network
/// stays reachable. A redirect from HTTPS down to HTTP is refused by Cronet.
final CronetEngine? appCronetEngine = _buildEngine();

CronetEngine? _buildEngine() {
  if (!Platform.isAndroid) return null;
  try {
    return CronetEngine.build(
      cacheMode: CacheMode.disabled,
      enableHttp2: true,
      enableQuic: true,
      enableBrotli: true,
      useBuiltInDnsResolver: false,
    );
  } on Object catch (e) {
    mainLog.w('HTTP: Cronet is unavailable, falling back to dart:io', e);
    return null;
  }
}

/// The dio adapter for [appCronetEngine], or the dart:io one without it.
///
/// The engine is shared, so closing the adapter leaves it open.
HttpClientAdapter createPlatformAdapter() {
  final engine = appCronetEngine;
  if (engine == null) return IOHttpClientAdapter();
  return SchemeRoutingAdapter(
    secure: CronetAdapter(engine, closeEngine: false),
    plain: IOHttpClientAdapter(),
  );
}

/// The `package:http` client for [appCronetEngine], or the dart:io one
/// without it.
///
/// The engine is shared, so closing the client leaves it open.
http.Client createPlatformClient() {
  final engine = appCronetEngine;
  if (engine == null) return http.Client();
  return SchemeRoutingClient(
    secure: CronetClient.fromCronetEngine(engine, closeEngine: false),
    plain: http.Client(),
  );
}

/// Sends `https://` requests through [secure] and everything else through
/// [plain].
class SchemeRoutingAdapter implements HttpClientAdapter {
  SchemeRoutingAdapter({required this.secure, required this.plain});

  final HttpClientAdapter secure;
  final HttpClientAdapter plain;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final adapter = options.uri.scheme == 'https' ? secure : plain;
    return adapter.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {
    secure.close(force: force);
    plain.close(force: force);
  }
}

/// Sends `https://` requests through [secure] and everything else through
/// [plain].
class SchemeRoutingClient extends http.BaseClient {
  SchemeRoutingClient({required this.secure, required this.plain});

  final http.Client secure;
  final http.Client plain;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final client = request.url.scheme == 'https' ? secure : plain;
    return client.send(request);
  }

  @override
  void close() {
    secure.close();
    plain.close();
  }
}
