import 'dart:async';
import 'dart:convert';

import 'package:boorusphere/data/repository/booru/parser/booru_parser.dart';
import 'package:boorusphere/data/repository/booru/utils/booru_auth.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/utils/extensions/string.dart';
import 'package:boorusphere/utils/http/auth_error.dart';
import 'package:boorusphere/utils/http/cloudflare.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:dio_smart_retry/dio_smart_retry.dart';
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:logging/logging.dart';

BooruScanner useBooruScanner(
  Dio client,
  List<BooruParser> parsers, [
  List<Object?> keys = const [],
]) {
  final scanner = useMemoized(() {
    return BooruScanner(parsers: parsers, client: client);
  }, [client, parsers, ...keys]);

  useEffect(() {
    return scanner.stop;
  }, [scanner]);

  return scanner;
}

enum _ScanType { search, suggestion, post }

/// High-level cause recorded when [BooruScanner.scan] fails to detect a
/// search engine.
enum ScanFailureReason {
  none,
  cloudflareChallenge,
  authRequired,
  unreachable,
  noEngine,
}

class _ScanResult {
  const _ScanResult({
    this.origin = '',
    this.parserId = '',
    this.authBuilderId,
    this.query = '',
    this.matched = false,
  });

  final String origin;
  final String parserId;
  final String query;
  final String? authBuilderId;

  /// Whether the parser named here read the probe it was sent under
  /// itself. A fallback result pairs one engine's query with another
  /// engine's reader, and the pair that kept its own answer is the one
  /// the notice can stand behind.
  final bool matched;

  static const empty = _ScanResult();
}

class BooruScanner {
  BooruScanner({required this.parsers, required this.client});

  final List<BooruParser> parsers;
  final Dio client;
  final _log = Logger('BooruScanner');

  late CancelToken _cancelToken = CancelToken();

  final _uiLogs = ValueNotifier(<String>[]);
  final _isScanning = ValueNotifier(false);
  final _failureReason = ValueNotifier(ScanFailureReason.none);
  ScanFailureReason _observedFailure = ScanFailureReason.none;

  ValueListenable<List<String>> get logs => _uiLogs;
  ValueListenable<bool> get isScanning => _isScanning;
  ValueListenable<ScanFailureReason> get failureReason => _failureReason;

  static int _failurePriority(ScanFailureReason reason) => switch (reason) {
    ScanFailureReason.none => 0,
    ScanFailureReason.noEngine => 1,
    ScanFailureReason.unreachable => 2,
    ScanFailureReason.authRequired => 3,
    ScanFailureReason.cloudflareChallenge => 4,
  };

  void _recordFailure(ScanFailureReason reason) {
    if (_failurePriority(reason) > _failurePriority(_observedFailure)) {
      _observedFailure = reason;
    }
  }

  _uilog([String msg = '']) {
    _uiLogs.value = [..._uiLogs.value, msg];
  }

  _clearUiLog() {
    _uiLogs.value = [];
  }

  /// A probe is a yes/no question, so it must answer quickly: the shared
  /// client's retry policy would turn one slow parser into minutes of
  /// scanning, and the server list waits on every parser at once.
  static const _probeTimeout = Duration(seconds: 8);

  /// How much of a post page is worth reading to judge it. Every board the
  /// scanner is asked about writes its title within the first five hundred
  /// bytes, so the rest of the document is markup the verdict will not use —
  /// and a post page is routinely a few hundred kilobytes.
  static const _postHeadLimit = 8 * 1024;

  Future<String> _readHead(ResponseBody body) async {
    final bytes = <int>[];
    try {
      // Breaking out of an `await for` unsubscribes, which is also how the
      // connection is handed back: a probe that read the whole page would hold
      // the socket open for the rest of the scan and buy certainty nobody asked
      // for.
      await for (final chunk in body.stream) {
        bytes.addAll(chunk);
        if (bytes.length >= _postHeadLimit) break;
      }
    } catch (e) {
      // A body that ends early still says something: whatever arrived before it
      // stopped is what the engine gets to judge.
      _log.v('Post probe body ended early: $e');
    }

    return utf8.decode(bytes, allowMalformed: true);
  }

  Future<_ScanResult> _scan(
    Server server, {
    required String host,
    required BooruParser parser,
    required _ScanType type,
  }) async {
    final loadQuery = _query(parser, type);
    if (loadQuery.isEmpty || _cancelToken.isCancelled) {
      return _ScanResult.empty;
    }

    final test = loadQuery
        .replaceAll('{tags}', '*')
        .replaceAll('{tag-part}', 'a')
        // sometimes realbooru won't show anything when limit is too low
        .replaceAll('{post-limit}', '30')
        // The probe has to ask for the page the reader will ask for first.
        // `{page-id}` and `{post-offset}` are counted from zero the way
        // `Server.searchUrlOf` fills them, so probing the second window would
        // judge an engine by a page nobody requests: a board with less than a
        // page of matches answers it without any entry at all, and the scan
        // then reports the host as having no engine even though its first page
        // parses fine. `{page-num}` is the ordinal the query-string engines
        // number from one, so it stays the first page.
        .replaceAll('{page-id}', '0')
        .replaceAll('{page-num}', '1')
        .replaceAll('{post-offset}', '0')
        .replaceAll('{post-id}', '100');
    try {
      final testUrl = '$host/$test';
      _uilog('→ checking ${type.name}::${parser.id}...');
      // Logged without credentials.
      _log.v('Scanning $testUrl');
      final options = Options(
        connectTimeout: _probeTimeout,
        sendTimeout: _probeTimeout,
        receiveTimeout: _probeTimeout,
        validateStatus: (it) => it == 200,
        headers: BooruAuth.headers(parser, server),
        responseType: type == _ScanType.post ? ResponseType.stream : null,
      );
      options.disableRetry = true;

      // Credentials ride along with the probe: a booru that gates its API
      // answers nothing without them, so a scan would report "no engine" for
      // a server the user can browse once the key is attached. They go in the
      // form that engine reads, which for a header engine means the URL the
      // probe is logged and sent as stays what it was.
      final probeUrl = BooruAuth.travelsInQuery(parser, server)
          ? server.appendCredentials(testUrl)
          : testUrl;
      final res = await client.get(
        probeUrl,
        options: options,
        cancelToken: _cancelToken,
      );

      final origin = res.redirects.isNotEmpty && res.realUri.hasAuthority
          ? res.realUri.origin
          : host;
      final body = res.data;

      if (type == _ScanType.post) {
        // A status code is not a page. The boards that gate access hand out
        // 200 for every path, so the answer has to be read before it counts:
        // whatever the engine calls a post page, and nothing else.
        final head = body is ResponseBody ? await _readHead(body) : '$body';
        if (!parser.isPostPage(head)) {
          _log.v('Post probe of $testUrl refused: not a post page');
          return _ScanResult.empty;
        }

        return _ScanResult(
          origin: origin,
          parserId: parser.id,
          query: parser.postUrl,
          matched: true,
        );
      }

      if (type == _ScanType.search) {
        if (isAuthFailurePayload(body)) {
          _recordFailure(ScanFailureReason.authRequired);
          return _ScanResult.empty;
        }

        if (parser.canParsePage(res)) {
          return _ScanResult(
            origin: origin,
            parserId: parser.id,
            query: parser.searchQuery,
            authBuilderId: parser.id,
            matched: true,
          );
        }

        final realParser = parsers.firstWhere(
          (x) => x.canParsePage(res),
          orElse: NoParser.new,
        );
        return _ScanResult(
          origin: origin,
          parserId: realParser.id,
          query: parser.searchQuery,
          authBuilderId: parser.id,
        );
      }

      if (type == _ScanType.suggestion) {
        if (parser.canParseSuggestion(res)) {
          return _ScanResult(
            origin: origin,
            parserId: parser.id,
            query: parser.suggestionQuery,
            matched: true,
          );
        }

        final realParser = parsers.firstWhere(
          (x) => x.canParseSuggestion(res),
          orElse: NoParser.new,
        );
        return _ScanResult(
          origin: origin,
          parserId: realParser.id,
          query: parser.suggestionQuery,
        );
      }

      return _ScanResult.empty;
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        rethrow;
      }

      if (type == _ScanType.search) {
        if (isCloudflareChallenge(e)) {
          _recordFailure(ScanFailureReason.cloudflareChallenge);
        } else if (isAuthRequired(e)) {
          _recordFailure(ScanFailureReason.authRequired);
        } else if (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.sendTimeout) {
          _recordFailure(ScanFailureReason.unreachable);
        }
      }

      return _ScanResult.empty;
    }
  }

  String _query(BooruParser parser, _ScanType type) => switch (type) {
    _ScanType.post => parser.postUrl,
    _ScanType.search => parser.searchQuery,
    _ScanType.suggestion => parser.suggestionQuery,
  };

  Future<_ScanResult> _performScans(
    String host, {
    required Server server,
    required _ScanType type,
    String preferEngine = '',
  }) async {
    /// Where a candidate belongs in the ordering [results] are picked from.
    ///
    /// The post pass asks every engine's page route against one host, and a
    /// page only has to carry a title and not be a known gate to count as an
    /// answer — which a soft 404, a catch-all app, or a login redirect passes
    /// on a route that is not this board's post page at all. Ranking by the
    /// parser id suffix alone let that stranger win and wrote a post address
    /// the host does not serve. The engine the search pass proved does know
    /// where its own posts live, so its template comes first; a foreign route
    /// is still allowed to answer when the proven engine has no page template
    /// of its own, which is how a Danbooru-shaped board read by another
    /// parser's JSON keeps a working link. The id suffix breaks ties, so the
    /// scan decides the same way every time it runs.
    int engineRank(String parserId) {
      if (preferEngine.isEmpty) return 0;
      return parserId.fileNameNoExt == preferEngine ? 0 : 1;
    }

    int rank(String a, String b) {
      final engine = engineRank(a).compareTo(engineRank(b));
      return engine != 0 ? engine : a.fileExt.compareTo(b.fileExt);
    }

    // Stable ties follow parser registration order. A direct match beats
    // every fallback, but higher-priority requests in flight still get a vote.
    final candidates = parsers
        .where((p) => _query(p, type).isNotEmpty)
        .toList();
    mergeSort(candidates, compare: (a, b) => rank(a.id, b.id));
    final token = _cancelToken;
    final done = Completer<void>();
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    unawaited(token.whenCancel.then((_) => finish()));
    final results = await Future.wait(
      candidates.mapIndexed((i, parser) async {
        if (i > 0) {
          final start = Completer<void>();
          final timer = Timer(Duration(milliseconds: i * 100), start.complete);
          try {
            await Future.any([start.future, done.future]);
          } finally {
            timer.cancel();
          }
        }
        if (done.isCompleted || token.isCancelled) return _ScanResult.empty;
        final result = await _scan(
          server,
          host: host,
          parser: parser,
          type: type,
        );
        if (result.matched) finish();
        return result;
      }),
    );
    if (token.isCancelled) throw token.cancelError!;
    mergeSort(
      results,
      compare: (a, b) {
        if (a.matched != b.matched) return a.matched ? -1 : 1;
        return rank(a.parserId, b.parserId);
      },
    );
    final firstFound = results.firstWhere(
      (it) => it.query.isNotEmpty && it.parserId.isNotEmpty,
      orElse: () =>
          _ScanResult(origin: host, authBuilderId: '', parserId: '', query: ''),
    );

    if (firstFound.parserId.isEmpty) {
      _uilog('no ${type.name}Query matched');
    } else {
      _uilog('${type.name}Query matched: ${firstFound.parserId}');
    }

    _uilog();
    return firstFound;
  }

  Future<Server> scan(Server server) async {
    final api = server.apiAddress.replaceFirst(RegExp(r'/+$'), '');
    final home = server.homepage.replaceFirst(RegExp(r'/+$'), '');
    var data = server.copyWith(
      homepage: home,
      apiAddr: server.apiAddr.isEmpty ? '' : api,
    );

    _cancelToken.cancel();
    final token = _cancelToken = CancelToken();
    _isScanning.value = true;
    _observedFailure = ScanFailureReason.none;
    _failureReason.value = ScanFailureReason.none;
    _clearUiLog();

    try {
      _uilog('Scanning search query...');
      final search = await _performScans(
        api,
        server: data,
        type: _ScanType.search,
      );
      data = data.copyWith(
        searchParserId: search.parserId,
        searchUrl: search.query,
        apiAddr: search.origin,
      );

      if (data.searchParserId.isEmpty) {
        _failureReason.value = _observedFailure == ScanFailureReason.none
            ? ScanFailureReason.noEngine
            : _observedFailure;
        return data.copyWith(
          apiAddr: data.apiAddr == data.homepage ? '' : data.apiAddr,
          id: data.id.isEmpty ? home.toUri().host : data.id,
        );
      }

      _uilog('Scanning suggestion query...');
      final engine = data.searchParserId.fileNameNoExt;
      final suggestion = await _performScans(
        api,
        server: data,
        type: _ScanType.suggestion,
        preferEngine: engine,
      );
      // Suggestions share the search endpoint and cannot follow a redirect
      // to a different origin without breaking search.
      if (suggestion.parserId.isNotEmpty) {
        if (suggestion.origin != data.apiAddr) {
          _uilog(
            'suggestion host ${suggestion.origin} differs from the api address',
          );
        } else {
          data = data.copyWith(
            suggestionParserId: suggestion.parserId,
            tagSuggestionUrl: suggestion.query,
          );
        }
      }

      _uilog('Scanning web post query...');
      final post = await _performScans(
        home,
        server: data,
        type: _ScanType.post,
        preferEngine: engine,
      );
      if (post.parserId.isNotEmpty) {
        data = data.copyWith(postUrl: post.query, homepage: post.origin);
      }

      // The probe is Scan mode's only way to learn the post address, and a
      // gated board can refuse it — but the dialect the search pass settled on
      // already knows where that engine's posts live, which is a better answer
      // than a link to the homepage. Manual adds carry the address anyway, and
      // a scan that found no engine at all has nothing to borrow it from.
      if (data.postUrl.isEmpty) {
        final dialect = parsers.firstWhereOrNull(
          (it) => it.id == data.searchParserId && it.postUrl.isNotEmpty,
        );
        if (dialect != null) {
          data = data.copyWith(postUrl: dialect.postUrl);
          _uilog('post page taken from ${dialect.id}');
        }
      }

      return data.copyWith(
        apiAddr: data.apiAddr == data.homepage ? '' : data.apiAddr,
        id: data.id.isEmpty ? home.toUri().host : data.id,
      );
    } finally {
      if (identical(_cancelToken, token)) _isScanning.value = false;
    }
  }

  Future<void> stop() async {
    _isScanning.value = false;
    _cancelToken.cancel();
  }
}
