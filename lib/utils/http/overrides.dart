import 'dart:io';

import 'package:boorusphere/utils/http/base.dart';
import 'package:boorusphere/utils/http/cookies.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';

class CustomHttpOverrides extends HttpOverrides {
  CustomHttpOverrides({required this.cookieJar});

  final CookieJar cookieJar;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return CustomHttpClient(
      super.createHttpClient(context),
      cookieJar: cookieJar,
    );
  }
}

class CustomHttpClient extends BaseHttpClient {
  CustomHttpClient(super.client, {required this.cookieJar});

  final CookieJar cookieJar;

  Future<HttpClientRequest> injectHeaders(
    Future<HttpClientRequest> httpClientRequest,
  ) async {
    final req = await httpClientRequest;

    final ua = req.headers[HttpHeaders.userAgentHeader];
    if (ua != null) {
      ua.removeWhere((it) => it.startsWith('Dart/'));
      req.headers.set(HttpHeaders.userAgentHeader, ua);
    }

    final cookies = await cookieJar.loadForRequest(req.uri);
    if (cookies.isNotEmpty) {
      final merged = mergeCookieHeaders(
        CookieManager.getCookies(cookies),
        req.headers[HttpHeaders.cookieHeader]?.join('; '),
      );
      if (merged.isNotEmpty) {
        req.headers.set(HttpHeaders.cookieHeader, merged);
      }
    }
    return req;
  }

  @override
  Future<HttpClientRequest> get(String host, int port, String path) {
    return injectHeaders(super.get(host, port, path));
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) {
    return injectHeaders(super.getUrl(url));
  }

  @override
  Future<HttpClientRequest> head(String host, int port, String path) {
    return injectHeaders(super.head(host, port, path));
  }

  @override
  Future<HttpClientRequest> headUrl(Uri url) {
    return injectHeaders(super.headUrl(url));
  }

  @override
  Future<HttpClientRequest> open(
    String method,
    String host,
    int port,
    String path,
  ) {
    return injectHeaders(super.open(method, host, port, path));
  }

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    return injectHeaders(super.openUrl(method, url));
  }
}
