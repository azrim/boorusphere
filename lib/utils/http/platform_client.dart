import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:boorusphere/utils/http/cookies.dart';
import 'package:boorusphere/utils/http/overrides.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:cronet_http/cronet_http.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:http/http.dart' as http;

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
HttpClientAdapter createPlatformAdapter({CookieJar? cookieJar}) {
  final engine = appCronetEngine;
  if (engine == null) return IOHttpClientAdapter();
  return SchemeRoutingAdapter(
    secure: CronetDioAdapter(
      CookieRedirectClient(
        CronetClient.fromCronetEngine(engine, closeEngine: false),
        cookieJar,
      ),
    ),
    plain: IOHttpClientAdapter(),
  );
}

/// Follows redirects one hop at a time so response cookies reach the jar
/// before the next request. Credentials never cross an origin boundary.
class CookieRedirectClient extends http.BaseClient {
  CookieRedirectClient(this.inner, this.jar);

  final http.Client inner;
  final CookieJar? jar;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!request.followRedirects || jar == null || request is! http.Request) {
      return inner.send(request);
    }
    var url = request.url;
    var method = request.method;
    var body = request.bodyBytes;
    final headers = <String, String>{
      for (final entry in request.headers.entries)
        entry.key.toLowerCase(): entry.value,
    };
    final initialCookies = await jar!.loadForRequest(url);
    final overrides = <String, String>{};
    for (final part in (headers[HttpHeaders.cookieHeader] ?? '').split(';')) {
      final pair = part.trim();
      final separator = pair.indexOf('=');
      if (separator <= 0) continue;
      final name = pair.substring(0, separator);
      final value = pair.substring(separator + 1);
      if (!initialCookies.any((it) => it.name == name && it.value == value)) {
        overrides[name] = value;
      }
    }
    final abort = request is http.Abortable
        ? (request as http.Abortable).abortTrigger
        : null;
    for (var hop = 0; ; hop++) {
      final next = http.AbortableRequest(method, url, abortTrigger: abort)
        ..followRedirects = false
        ..headers.addAll(headers)
        ..bodyBytes = body;
      final response = await inner.send(next);
      final rawCookies = response.headers[HttpHeaders.setCookieHeader];
      final responseCookies = <Cookie>[];
      if (rawCookies != null) {
        for (final raw in rawCookies.split(RegExp(r',(?=[^;]+?=)'))) {
          try {
            responseCookies.add(Cookie.fromSetCookieValue(raw));
          } on FormatException {
            // Ignore an invalid cookie without losing the response.
          }
        }
        await jar!.saveFromResponse(url, responseCookies);
      }
      final status = response.statusCode;
      final location = response.headers[HttpHeaders.locationHeader];
      if (location == null || !{301, 302, 303, 307, 308}.contains(status)) {
        return response;
      }
      if (hop >= request.maxRedirects) {
        await response.stream.drain<void>();
        throw http.ClientException('Redirect limit exceeded', url);
      }
      final target = url.resolve(location);
      if (target.scheme != 'https') {
        await response.stream.drain<void>();
        throw http.ClientException('HTTPS redirect to insecure URL', target);
      }
      await response.stream.drain<void>();
      if (url.origin != target.origin) {
        headers.remove(HttpHeaders.authorizationHeader);
        headers.remove(HttpHeaders.proxyAuthorizationHeader);
        headers.remove(HttpHeaders.cookieHeader);
        overrides.clear();
      } else {
        for (final cookie in responseCookies) {
          if (_cookieAppliesToRedirect(cookie, url, target)) {
            overrides.remove(cookie.name);
          }
        }
      }
      if (status == 303 && method != 'HEAD' ||
          (status == 301 || status == 302) && method == 'POST') {
        method = 'GET';
        body = Uint8List(0);
        headers.remove(HttpHeaders.contentLengthHeader);
        headers.remove(HttpHeaders.contentTypeHeader);
      }
      final cookies = await jar!.loadForRequest(target);
      final merged = mergeCookieHeaders(
        CookieManager.getCookies(cookies),
        overrides.entries.map((it) => '${it.key}=${it.value}').join('; '),
      );
      if (merged.isEmpty) {
        headers.remove(HttpHeaders.cookieHeader);
      } else {
        headers[HttpHeaders.cookieHeader] = merged;
      }
      url = target;
    }
  }

  @override
  void close() => inner.close();
}

bool _cookieAppliesToRedirect(Cookie cookie, Uri source, Uri target) {
  final domain = cookie.domain?.replaceFirst(RegExp(r'^\.'), '').toLowerCase();
  final host = source.host.toLowerCase();
  if (domain != null &&
      domain.isNotEmpty &&
      host != domain &&
      !host.endsWith('.$domain')) {
    return false;
  }
  final sourcePath = source.path.isEmpty ? '/' : source.path;
  final lastSlash = sourcePath.lastIndexOf('/');
  final defaultPath = lastSlash <= 0 ? '/' : sourcePath.substring(0, lastSlash);
  final path = cookie.path?.startsWith('/') == true
      ? cookie.path!
      : defaultPath;
  final targetPath = target.path.isEmpty ? '/' : target.path;
  return targetPath == path ||
      (targetPath.startsWith(path) &&
          (path.endsWith('/') ||
              (targetPath.length > path.length &&
                  targetPath[path.length] == '/')));
}

/// The `package:http` client for [appCronetEngine], or the dart:io one
/// without it.
///
/// The engine is shared, so closing the client leaves it open. The dart:io
/// client gets the shared cookie jar's cookies from [CustomHttpOverrides];
/// Cronet's requests get them from [JarCookieClient].
http.Client createPlatformClient() {
  final engine = appCronetEngine;
  if (engine == null) return http.Client();
  return SchemeRoutingClient(
    secure: JarCookieClient(
      CronetClient.fromCronetEngine(engine, closeEngine: false),
    ),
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

/// A dio adapter over a `package:http` client such as Cronet's.
///
/// The client follows redirects itself and reports only the address the
/// answer came from, so that address is handed to dio as the one redirect
/// record: [Response.realUri] then names the host that answered, which the
/// server scan stores as the board's origin and the cookie manager files the
/// answer's cookies under. The intermediate hops are not reported, so the
/// record carries a nominal 302.
///
/// `receiveTimeout` between body chunks is applied by dio itself; here the
/// connect and receive timeouts together bound the wait for the headers.
class CronetDioAdapter implements HttpClientAdapter {
  CronetDioAdapter(this.client);

  final http.Client client;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // Completing this aborts the request: on cancel, on a timeout, when the
    // body is done, or when dio closes the body early. The native request is
    // released once nothing can abort it any more.
    final finished = Completer<void>();
    void finish() {
      if (!finished.isCompleted) finished.complete();
    }

    final request =
        http.AbortableRequest(
            options.method,
            options.uri,
            abortTrigger: cancelFuture == null
                ? finished.future
                : Future.any([cancelFuture, finished.future]),
          )
          ..followRedirects = options.followRedirects
          ..maxRedirects = options.maxRedirects;
    options.headers.forEach((name, value) {
      if (value == null) return;
      request.headers[options.preserveHeaderCase ? name : name.toLowerCase()] =
          value is Iterable ? value.join(', ') : '$value';
    });
    if (requestStream != null) {
      final body = BytesBuilder(copy: false);
      await requestStream.forEach(body.add);
      request.bodyBytes = body.takeBytes();
    }

    final timeout =
        (options.connectTimeout ?? Duration.zero) +
        (options.receiveTimeout ?? Duration.zero);
    final http.StreamedResponse response;
    try {
      final sent = client.send(request);
      response = timeout == Duration.zero
          ? await sent
          : await sent.timeout(
              timeout,
              onTimeout: () => throw DioException.receiveTimeout(
                timeout: timeout,
                requestOptions: options,
              ),
            );
    } catch (_) {
      finish();
      rethrow;
    }

    final stream = response.stream
        .map((chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk))
        .transform(
          StreamTransformer<Uint8List, Uint8List>.fromHandlers(
            handleDone: (sink) {
              finish();
              sink.close();
            },
            handleError: (error, stack, sink) {
              finish();
              sink.addError(error, stack);
            },
          ),
        );

    final answeredFrom = response is http.BaseResponseWithUrl
        ? (response as http.BaseResponseWithUrl).url
        : null;
    return ResponseBody(
      stream,
      response.statusCode,
      statusMessage: response.reasonPhrase,
      isRedirect: response.isRedirect,
      redirects: [
        if (answeredFrom != null && answeredFrom != options.uri)
          RedirectRecord(HttpStatus.found, request.method, answeredFrom),
      ],
      onClose: finish,
      headers: {
        for (final header in response.headers.entries)
          options.preserveHeaderCase ? header.key : header.key.toLowerCase(): [
            header.value,
          ],
      },
    );
  }

  @override
  void close({bool force = false}) => client.close();
}

/// Adds the shared cookie jar's cookies for the request's address to
/// [inner]'s requests, the way [CustomHttpOverrides] does for dart:io.
///
/// The jar is read from the installed [CustomHttpOverrides] at send time, so
/// the client follows the jar the app currently runs with. A cookie the
/// request already carries, such as a browser clearance, wins over the jar's
/// cookie of the same name.
class JarCookieClient extends http.BaseClient {
  JarCookieClient(this.inner, {CookieJar? Function()? cookieJar})
    : _cookieJar = cookieJar ?? _installedCookieJar;

  final http.Client inner;
  final CookieJar? Function() _cookieJar;

  static CookieJar? _installedCookieJar() {
    final overrides = HttpOverrides.current;
    return overrides is CustomHttpOverrides ? overrides.cookieJar : null;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final jar = _cookieJar();
    if (jar != null) {
      final cookies = await jar.loadForRequest(request.url);
      if (cookies.isNotEmpty) {
        final merged = mergeCookieHeaders(
          CookieManager.getCookies(cookies),
          request.headers[HttpHeaders.cookieHeader],
        );
        if (merged.isNotEmpty) {
          request.headers[HttpHeaders.cookieHeader] = merged;
        }
      }
    }
    return CookieRedirectClient(inner, jar).send(request);
  }

  @override
  void close() => inner.close();
}
