import 'dart:io';

import 'package:boorusphere/utils/logger.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:http/http.dart' as http;
import 'package:native_dio_adapter/native_dio_adapter.dart';

/// The Chromium network stack the app's requests go through.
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
  return CronetAdapter(engine, closeEngine: false);
}

/// The `package:http` client for [appCronetEngine], or the dart:io one
/// without it.
///
/// The engine is shared, so closing the client leaves it open.
http.Client createPlatformClient() {
  final engine = appCronetEngine;
  if (engine == null) return http.Client();
  return CronetClient.fromCronetEngine(engine, closeEngine: false);
}
