import 'dart:convert';

import 'package:boorusphere/utils/http/cloudflare.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

/// A session the in-app browser solved, kept so the API client can reuse it.
///
/// Some servers answer every client that cannot run JavaScript with a
/// challenge page. Once the user has answered it in the WebView, the clearance
/// cookie and the browser's User-Agent are the two things that must travel
/// together: Cloudflare ties the cookie to the agent that earned it, so sending
/// one without the other is challenged again.
@immutable
class WebClearance {
  const WebClearance({required this.userAgent, required this.cookies});

  /// The exact User-Agent the browser sent while earning [cookies].
  final String userAgent;

  /// The cookies as they came back from the browser, `name=value; name=value`.
  final String cookies;

  String encode() => jsonEncode({'ua': userAgent, 'cookie': cookies});

  /// Reads an entry, or null when the stored value predates this format or was
  /// written by hand.
  static WebClearance? tryParse(Object? raw) {
    if (raw is! String) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return null;
      final userAgent = data['ua'];
      final cookies = data['cookie'];
      if (userAgent is! String || cookies is! String) return null;
      if (userAgent.isEmpty || cookies.isEmpty) return null;
      return WebClearance(userAgent: userAgent, cookies: cookies);
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is WebClearance &&
      other.userAgent == userAgent &&
      other.cookies == cookies;

  @override
  int get hashCode => Object.hash(userAgent, cookies);
}

/// Stores one [WebClearance] per host.
///
/// Entries also cover the host's subdomains: the API and the image CDN of the
/// same site are separate origins, and the browser usually clears both at once.
class WebClearanceRepo {
  WebClearanceRepo(this.box);

  /// The open box, or null when boot could not open it. A missing box only
  /// costs persistence; the clearance still works for this run.
  final Box<String>? box;

  /// Values read from [box], parsed once. Hive keeps the entries in memory, so
  /// every request can ask without touching the disk.
  Map<String, WebClearance>? _entries;

  /// Values written while [box] is unavailable or a write failed.
  final Map<String, WebClearance> _memory = {};

  static const String key = 'web_clearance';

  static WebClearanceRepo open() {
    return WebClearanceRepo(Hive.isBoxOpen(key) ? Hive.box<String>(key) : null);
  }

  static Future<void> prepare() => Hive.openBox<String>(key);

  /// The entry whose host is [host] or one of its parents, preferring the most
  /// specific one (the longest match), or null when nothing was solved for it.
  WebClearance? forHost(String host) {
    final rule = ruleFor(host);
    return rule == null ? null : _read()[rule];
  }

  /// The stored host whose entry [forHost] answers for [host], or null.
  String? ruleFor(String host) {
    final target = host.toLowerCase();
    if (target.isEmpty) return null;

    String? match;
    for (final rule in _read().keys) {
      final applies = target == rule || target.endsWith('.$rule');
      if (!applies || rule.length <= (match?.length ?? -1)) continue;
      match = rule;
    }
    return match;
  }

  /// Drops the entry stored for [rule], as [ruleFor] names it.
  ///
  /// A request that carried the entry and was challenged again proves it
  /// stale: replaying it only keeps the browser's agent on a host that no
  /// longer accepts the pair, so the client goes back to its own agent until
  /// the browser earns a new one.
  ///
  /// With [only], the entry is dropped only while it is still that session:
  /// one saved after the stale request left is kept.
  Future<void> forget(String rule, {WebClearance? only}) {
    final key = rule.trim().toLowerCase();
    if (only != null && _read()[key] != only) return Future.value();
    return _forgetAll({key});
  }

  /// Drops every entry that belongs to none of [origins], compared by
  /// registrable site so the CDN hosts a server's challenge also cleared stay
  /// with it.
  ///
  /// Called when servers leave the list: an entry carries the browser's agent
  /// and its cookies, and a server added again later must not inherit a
  /// session solved for the one that was removed.
  Future<void> retainSites(Iterable<Uri> origins) {
    final sites = origins.where((it) => it.hasScheme && it.host.isNotEmpty);
    final orphaned = _read().keys.where((rule) {
      final ruleOrigin = Uri(scheme: 'https', host: rule);
      return !sites.any((site) => sameClearanceSite(site, ruleOrigin));
    }).toSet();
    return _forgetAll(orphaned);
  }

  Future<void> _forgetAll(Set<String> rules) async {
    if (rules.isEmpty) return;
    final entries = _read();
    for (final rule in rules) {
      entries.remove(rule);
      _memory.remove(rule);
    }

    final target = box;
    if (target == null) return;
    try {
      final keys = target.keys
          .where((it) => rules.contains('$it'.trim().toLowerCase()))
          .toList();
      if (keys.isNotEmpty) await target.deleteAll(keys);
    } catch (e, stack) {
      debugPrint('WebClearance: failed to drop $rules: $e\n$stack');
    }
  }

  /// Remembers what the browser earned for [host].
  Future<void> save({
    required String host,
    required String userAgent,
    required String cookies,
  }) async {
    final normalizedHost = host.trim().toLowerCase();
    if (normalizedHost.isEmpty || userAgent.isEmpty || cookies.isEmpty) return;
    final clearance = WebClearance(userAgent: userAgent, cookies: cookies);
    final entries = _read();
    final staleMemoryKeys = entries.keys
        .where(
          (it) => it != normalizedHost && it.toLowerCase() == normalizedHost,
        )
        .toList();
    for (final stale in staleMemoryKeys) {
      entries.remove(stale);
      _memory.remove(stale);
    }
    entries[normalizedHost] = clearance;
    _memory[normalizedHost] = clearance;

    final target = box;
    if (target == null) return;
    try {
      final staleBoxKeys = target.keys
          .where(
            (it) =>
                '$it' != normalizedHost &&
                '$it'.toLowerCase() == normalizedHost,
          )
          .toList();
      for (final stale in staleBoxKeys) {
        await target.delete(stale);
      }
      await target.put(normalizedHost, clearance.encode());
      _memory.remove(normalizedHost);
    } catch (e, stack) {
      debugPrint('WebClearance: failed to store "$normalizedHost": $e\n$stack');
    }
  }

  Map<String, WebClearance> _read() {
    final cached = _entries;
    if (cached != null) {
      cached.addAll(_memory);
      return cached;
    }

    final entries = <String, WebClearance>{};
    final target = box;
    if (target != null) {
      for (final key in target.keys) {
        final rawKey = '$key';
        final normalizedKey = rawKey.trim().toLowerCase();
        if (normalizedKey.isEmpty) continue;
        final parsed = WebClearance.tryParse(target.get(key));
        if (parsed != null &&
            (rawKey == normalizedKey || !entries.containsKey(normalizedKey))) {
          entries[normalizedKey] = parsed;
        }
      }
    }
    entries.addAll(_memory);
    return _entries = entries;
  }
}
