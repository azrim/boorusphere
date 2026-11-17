import 'dart:io';

import 'package:boorusphere/data/dio/headers_factory.dart';
import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/utils/http/cookies.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'post_headers_factory.g.dart';

String createReferer(String url) {
  final uri = Uri.parse(url);
  final path = uri.path.replaceAll(RegExp('/+'), '/');
  return uri.replace(path: uri.hasAbsolutePath ? path : '/').toString();
}

/// The fields [postHeadersFactory] actually reads off a post.
///
/// Keying the provider family by the whole [Post] made every lookup hash all
/// five tag lists of a post (the Freezed equality compares them deeply) for a
/// value that only depends on two URLs.
typedef PostHeadersKey = ({String refererUrl, String mediaUrl});

PostHeadersKey postHeadersKeyOf(Post post, {String? mediaUrl}) {
  final target = mediaUrl != null && mediaUrl.isNotEmpty
      ? mediaUrl
      : post.content.url;
  return (
    refererUrl: post.postUrl.isEmpty ? target : post.postUrl,
    mediaUrl: target,
  );
}

/// Identity of the headers a `CachedNetworkImage` sends.
///
/// `CachedNetworkImageProvider` compares only URL, scale and target size, so
/// an image widget rebuilt with a solved clearance keeps its failed state
/// unless its widget key tracks the headers that gate the request.
int postHeadersSignature(Map<String, String>? headers) {
  if (headers == null || headers.isEmpty) return 0;
  String? header(String name) {
    final direct = headers[name];
    if (direct != null) return direct;
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name) return entry.value;
    }
    return null;
  }

  return Object.hash(
    header(HttpHeaders.userAgentHeader),
    header(HttpHeaders.cookieHeader),
    header(HttpHeaders.refererHeader),
  );
}

@riverpod
Map<String, String> postHeadersFactory(
  Ref ref,
  PostHeadersKey key, {
  List<Cookie> cookies = const [],
}) {
  // A clearance solved in the in-app browser changes the UA and the cookies
  // this factory bakes in. The revision counter is what tells an element that
  // stays alive across the challenge flow (the viewer, the timeline
  // thumbnails, the media cache download) to rebuild with the new pair.
  ref.watch(clearanceRevisionProvider);

  final versionRepo = ref.read(versionRepoProvider);
  final referer = createReferer(key.refererUrl);

  final headers = HeadersFactory.builder()
      .setCookies(cookies)
      .setReferer(referer)
      .setUserAgent(versionRepo.current)
      .build();

  // The file request goes to the CDN, which a challenged server guards with
  // the same clearance as the API. The cookie only counts when it arrives
  // with the agent that earned it, so both are taken from the same session.
  final media = Uri.tryParse(key.mediaUrl);
  final clearance = media == null
      ? null
      : ref.read(webClearanceRepoProvider).forHost(media.host);
  if (clearance != null) {
    headers[HttpHeaders.userAgentHeader] = clearance.userAgent;
    final merged = mergeCookieHeaders(
      headers[HttpHeaders.cookieHeader],
      clearance.cookies,
    );
    if (merged.isNotEmpty) {
      headers[HttpHeaders.cookieHeader] = merged;
    }
  }

  return headers;
}
