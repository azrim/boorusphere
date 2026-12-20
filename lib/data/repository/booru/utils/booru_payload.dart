import 'dart:convert';
import 'dart:isolate';

import 'package:boorusphere/data/repository/booru/entity/parsed_page.dart';
import 'package:boorusphere/data/repository/booru/parser/booru_parser.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/utils/http/auth_error.dart';
import 'package:dio/dio.dart';

/// The body size from which a booru answer is decoded on a worker isolate.
///
/// A page of posts runs to hundreds of kilobytes, and decoding and parsing it
/// on the UI isolate drops frames while the grid is still scrolling. A
/// suggestion answer is a few kilobytes, which decodes faster in place than
/// the hop to a worker costs.
const kBooruOffloadThreshold = 32 * 1024;

/// A decoded booru body: [data] is what the parsers read, and [jsonError] is
/// set when the text looked like JSON but did not decode, in which case
/// [data] is the text itself.
typedef BooruPayload = ({Object? data, Object? jsonError});

/// Decodes [bytes] the way every parser expects to read them.
///
/// Malformed UTF-8 is tolerated rather than thrown: several engines serve
/// tags with broken encodings, and one bad tag must not lose the page.
BooruPayload decodeBooruPayload(List<int> bytes) {
  final text = utf8.decode(bytes, allowMalformed: true);
  final trimmed = text.trimLeft();
  if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) {
    return (data: text, jsonError: null);
  }
  try {
    return (data: json.decode(text), jsonError: null);
  } catch (e) {
    return (data: text, jsonError: e);
  }
}

/// [decodeBooruPayload], on a worker isolate once [bytes] reach
/// [kBooruOffloadThreshold].
///
/// The result comes back through `Isolate.exit`, which hands the decoded
/// graph over without copying it on the UI isolate.
Future<BooruPayload> decodeBooruPayloadOffUi(List<int> bytes) async {
  if (bytes.length < kBooruOffloadThreshold) return decodeBooruPayload(bytes);
  return Isolate.run(() => decodeBooruPayload(bytes));
}

/// Whether [res] is an empty result rather than a payload no parser reads.
///
/// The shape of an empty result belongs to the engine, so the parsers answer
/// it: a bare empty string and an empty list are empty by construction, and
/// everything else is offered to every registered parser.
bool isEmptyBooruPayload(Iterable<BooruParser> parsers, Response res) {
  final data = res.data;
  if (data is String && data.trim().isEmpty) return true;
  if (data is List) return data.isEmpty;
  return parsers.any((it) => it.isEmptyPayload(res));
}

/// How a page answer was read.
enum BooruPageVerdict {
  /// The configured parser read it.
  configured,

  /// Another registered parser recognised it.
  resolved,

  /// No parser read it, and it is a well-formed empty result.
  empty,

  /// No parser read it, and it is not an empty result.
  unparsable,

  /// The engine refused the request for the account while reporting success.
  authRequired,
}

/// The outcome of [resolveBooruPage]: the [page] that was read, the id of the
/// parser that read it, and the JSON error the decode hit, if any.
typedef BooruPageResolution = ({
  BooruPageVerdict verdict,
  ParsedPage page,
  String parserId,
  Object? jsonError,
});

/// Decodes a page answer and reads it with the first parser that accepts it.
///
/// [configured] is tried first, then every parser in [parsers]. Decoding and
/// parsing run together so a page that goes to a worker isolate is decoded
/// there and only the posts come back.
BooruPageResolution resolveBooruPage({
  required List<BooruParser> parsers,
  required BooruParser configured,
  required Server server,
  required List<int> bytes,
}) {
  final payload = decodeBooruPayload(bytes);
  final data = payload.data;
  final jsonError = payload.jsonError;
  if (isAuthFailurePayload(data)) {
    return (
      verdict: BooruPageVerdict.authRequired,
      page: const ParsedPage.empty(),
      parserId: '',
      jsonError: jsonError,
    );
  }

  final res = Response(requestOptions: RequestOptions(), data: data);
  if (configured.canParsePage(res)) {
    return (
      verdict: BooruPageVerdict.configured,
      page: configured.parsePage(server, res),
      parserId: configured.id,
      jsonError: jsonError,
    );
  }

  for (final parser in parsers) {
    if (parser.id.isEmpty || !parser.canParsePage(res)) continue;
    return (
      verdict: BooruPageVerdict.resolved,
      page: parser.parsePage(server, res),
      parserId: parser.id,
      jsonError: jsonError,
    );
  }

  return (
    verdict: isEmptyBooruPayload(parsers, res)
        ? BooruPageVerdict.empty
        : BooruPageVerdict.unparsable,
    page: const ParsedPage.empty(),
    parserId: '',
    jsonError: jsonError,
  );
}

/// [resolveBooruPage], on a worker isolate once [bytes] reach
/// [kBooruOffloadThreshold].
///
/// The work is handed over from here rather than from the caller so the
/// closure captures only these arguments: a closure built inside a repository
/// method can share a context with the repository, whose HTTP client cannot
/// cross an isolate boundary.
Future<BooruPageResolution> resolveBooruPageOffUi({
  required List<BooruParser> parsers,
  required BooruParser configured,
  required Server server,
  required List<int> bytes,
}) async {
  if (bytes.length < kBooruOffloadThreshold) {
    return resolveBooruPage(
      parsers: parsers,
      configured: configured,
      server: server,
      bytes: bytes,
    );
  }
  return Isolate.run(
    () => resolveBooruPage(
      parsers: parsers,
      configured: configured,
      server: server,
      bytes: bytes,
    ),
  );
}
