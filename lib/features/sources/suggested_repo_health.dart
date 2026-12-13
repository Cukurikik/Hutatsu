import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/async/single_flight.dart';
import '../../core/cache/memory_cache.dart';
import '../../core/network/network_client.dart';
import '../../core/time/clock.dart';
import 'suggested_repos.dart';

/// Honest three-state availability of a suggested repository/addon,
/// proven by fetching its index/manifest only (ronde 48).
///
/// * [healthy] — the index/manifest answered 200 and parsed into the
///   shape its loader needs, with at least one entry.
/// * [broken] — the index/manifest definitively failed: a 4xx HTTP
///   status (other than 429), a 200 body that is not the expected
///   shape, or an index/manifest that no longer meets the suggestion
///   criteria (a Stremio manifest now declaring adult or
///   configuration-required, an index whose every entry is
///   NSFW-flagged). The tile badges it; it is never silently removed
///   and adding it manually stays possible.
/// * [unknown] — health could not be proven either way: not checked
///   yet, rate-limited (429), a 5xx answer, a timeout, a network
///   failure, or a parseable but empty index (empty is not proof of
///   death). Unknown is never displayed as broken.
enum SuggestedRepoHealth { healthy, broken, unknown }

/// Lazy, polite health checker for the curated suggestions.
///
/// Nothing is fetched when a suggestion surface opens — opening a
/// dialog keeps its ronde-45..47 zero-fetch semantics. A check runs
/// only when the user taps "Check availability" in the section, and
/// then only for the entries that surface shows:
///
/// * Results are cached in a [MemoryCache] (ronde 37) driven by the
///   injected [Clock] (ronde 36): a proven healthy/broken result is
///   fresh for [defaultTtl] (24h — repository health changes slowly,
///   and re-proving it more often would only hammer small hosts), an
///   [SuggestedRepoHealth.unknown] result for [defaultUnknownTtl]
///   (1h, so a transient failure is retried sooner but a dead or
///   rate-limiting host is not re-hit on every tap). A fresh cached
///   result means zero fetches, including when the section reopens.
///   The cache is in-memory only: an app restart forgets it, which
///   the explicit tap makes acceptable — no background schedule
///   fetches anything on its own.
/// * At most [defaultMaxConcurrentHosts] hosts are checked at once
///   and entries on the same host are checked strictly one after
///   another, so one host never sees a burst from a check run.
/// * A 429 stops all further fetches to that host for
///   [defaultHostCooldown] (1h); its remaining entries report
///   [SuggestedRepoHealth.unknown], never broken.
/// * Every fetch is bounded by [defaultRequestTimeout] on top of the
///   Dio profile timeouts; a timeout is unknown, not broken.
/// * Only index/manifest files are fetched — never an extension,
///   plugin, catalogue entry, stream, or subtitle — and nothing
///   fetched is executed. No URL is logged or reported anywhere.
class SuggestedRepoHealthChecker {
  SuggestedRepoHealthChecker({
    Dio? dio,
    Clock? clock,
    this.ttl = defaultTtl,
    this.unknownTtl = defaultUnknownTtl,
    this.hostCooldown = defaultHostCooldown,
    this.requestTimeout = defaultRequestTimeout,
    this.maxConcurrentHosts = defaultMaxConcurrentHosts,
  }) : _dio = dio ?? NetworkClientProfile.suggestedRepoHealth.create(),
       _clock = clock ?? const SystemClock() {
    _cache = MemoryCache<String, SuggestedRepoHealth>(
      capacity: 256,
      ttl: ttl,
      clock: _clock,
    );
    _cooledHosts = MemoryCache<String, bool>(
      capacity: 256,
      ttl: hostCooldown,
      clock: _clock,
    );
  }

  /// The process-wide checker the suggestion sections share, so a
  /// result proven in one dialog is fresh in every other dialog.
  /// Tests inject their own instance with a fake transport/clock.
  static final SuggestedRepoHealthChecker shared =
      SuggestedRepoHealthChecker();

  static const Duration defaultTtl = Duration(hours: 24);
  static const Duration defaultUnknownTtl = Duration(hours: 1);
  static const Duration defaultHostCooldown = Duration(hours: 1);
  static const Duration defaultRequestTimeout = Duration(seconds: 10);
  static const int defaultMaxConcurrentHosts = 3;

  /// Freshness of a proven healthy/broken result.
  final Duration ttl;

  /// Freshness of an unknown result (shorter: retry sooner, but not
  /// on every tap).
  final Duration unknownTtl;

  /// How long a host that answered 429 is left alone.
  final Duration hostCooldown;

  /// Hard bound on one index/manifest fetch.
  final Duration requestTimeout;

  /// Hosts checked in parallel; entries per host stay sequential.
  final int maxConcurrentHosts;

  final Dio _dio;
  final Clock _clock;
  late final MemoryCache<String, SuggestedRepoHealth> _cache;
  late final MemoryCache<String, bool> _cooledHosts;
  final SingleFlight<String, SuggestedRepoHealth> _inFlight = SingleFlight();

  String _key(SuggestedRepo repo) =>
      suggestedRepoUrlKey(repo.format, repo.url);

  /// The fresh cached health of [repo], or null when it has not been
  /// checked within its TTL. Pure read: never fetches.
  SuggestedRepoHealth? peek(SuggestedRepo repo) => _cache.peek(_key(repo));

  /// Checks one suggestion, serving a fresh cached result without a
  /// fetch and sharing one in-flight check between concurrent
  /// callers for the same entry.
  Future<SuggestedRepoHealth> check(SuggestedRepo repo) {
    final cached = peek(repo);
    if (cached != null) return Future.value(cached);
    return _inFlight.run(_key(repo), () async {
      final health = await _checkUncached(repo);
      _cache.put(
        _key(repo),
        health,
        ttl: health == SuggestedRepoHealth.unknown ? unknownTtl : ttl,
      );
      return health;
    });
  }

  /// Checks [repos] politely: grouped by host, at most
  /// [maxConcurrentHosts] host queues at once, sequential within a
  /// host. [onResult] fires per entry as its result lands (cached
  /// results included, without a fetch) so tiles can badge
  /// progressively. Duplicate entries are checked once.
  Future<void> checkAll(
    List<SuggestedRepo> repos, {
    void Function(SuggestedRepo repo, SuggestedRepoHealth health)? onResult,
  }) async {
    final byHost = <String, List<SuggestedRepo>>{};
    final seen = <String>{};
    for (final repo in repos) {
      if (!seen.add(_key(repo))) continue;
      final host = Uri.tryParse(repo.url)?.host ?? '';
      byHost.putIfAbsent(host, () => []).add(repo);
    }
    final queues = byHost.values.toList();
    var next = 0;
    Future<void> worker() async {
      while (next < queues.length) {
        final queue = queues[next++];
        for (final repo in queue) {
          final health = await check(repo);
          onResult?.call(repo, health);
        }
      }
    }

    final workers = maxConcurrentHosts < 1 ? 1 : maxConcurrentHosts;
    await Future.wait([
      for (var i = 0; i < workers && i < queues.length; i++) worker(),
    ]);
  }

  Future<SuggestedRepoHealth> _checkUncached(SuggestedRepo repo) async {
    try {
      return switch (repo.format) {
        SuggestedRepoFormat.cloudstream => await _checkCloudStream(repo),
        SuggestedRepoFormat.aniyomi ||
        SuggestedRepoFormat.mihon => await _checkBaseIndex(repo),
        _ => await _checkSingleIndex(repo),
      };
    } catch (_) {
      // A checker bug or transport surprise must never crash the
      // suggestion surface or masquerade as proven broken.
      return SuggestedRepoHealth.unknown;
    }
  }

  /// One fetch, classified. Returns the decoded JSON on a proven
  /// 200, or the health state that stopped the check.
  Future<({SuggestedRepoHealth? health, Object? json})> _fetchJson(
    String url,
  ) async {
    final host = Uri.tryParse(url)?.host ?? '';
    if (_cooledHosts.peek(host) == true) {
      return (health: SuggestedRepoHealth.unknown, json: null);
    }
    final Response<List<int>> response;
    try {
      response = await _dio
          .get<List<int>>(url)
          .timeout(requestTimeout);
    } on TimeoutException {
      return (health: SuggestedRepoHealth.unknown, json: null);
    } on DioException catch (e) {
      // Timeout / connection failure proves nothing about the repo.
      // A status-bearing error is classified by its status instead.
      final status = e.response?.statusCode;
      if (status == null) {
        return (health: SuggestedRepoHealth.unknown, json: null);
      }
      return (health: _classifyStatus(host, status), json: null);
    }
    final status = response.statusCode ?? 0;
    if (status != 200) {
      return (health: _classifyStatus(host, status), json: null);
    }
    final bytes = response.data ?? const <int>[];
    try {
      return (health: null, json: jsonDecode(utf8.decode(bytes)));
    } on FormatException {
      return (health: SuggestedRepoHealth.broken, json: null);
    }
  }

  SuggestedRepoHealth _classifyStatus(String host, int status) {
    if (status == 429) {
      // Rate-limited: leave the host alone for the cooldown and
      // report unknown — 429 proves the host is up, not broken.
      _cooledHosts.put(host, true);
      return SuggestedRepoHealth.unknown;
    }
    if (status >= 500) {
      // A server error is transient until proven otherwise (the
      // ronde-47 502 candidates); it never badges a repo broken.
      return SuggestedRepoHealth.unknown;
    }
    return SuggestedRepoHealth.broken;
  }

  bool _isNonEmptyList(Object? json) => json is List && json.isNotEmpty;

  /// Every entry carries [flag] true: the index has become an
  /// adult-only catalogue, which suggestion criteria exclude.
  bool _allFlagged(Object? json, String flag) =>
      json is List &&
      json.isNotEmpty &&
      json.every((entry) => entry is Map && entry[flag] == true);

  /// List-shaped index verdict: non-empty healthy, empty unknown
  /// (parseable but proves nothing), non-list broken.
  SuggestedRepoHealth _listVerdict(Object? json) {
    if (json is! List) return SuggestedRepoHealth.broken;
    if (json.isEmpty) return SuggestedRepoHealth.unknown;
    return SuggestedRepoHealth.healthy;
  }

  bool _stremioGateFailed(Map<dynamic, dynamic> manifest) {
    final hints = manifest['behaviorHints'];
    return hints is Map &&
        (hints['adult'] == true ||
            hints['configurationRequired'] == true);
  }

  /// Formats whose suggestion URL is the index/manifest itself.
  Future<SuggestedRepoHealth> _checkSingleIndex(SuggestedRepo repo) async {
    final result = await _fetchJson(repo.url);
    if (result.health != null) return result.health!;
    final json = result.json;
    return switch (repo.format) {
      // Native manifest: {sources: [...]}; an all-NSFW source list
      // no longer meets the suggestion criteria.
      SuggestedRepoFormat.hutatsu => switch (json) {
        Map() when _allFlagged(json['sources'], 'nsfw') =>
          SuggestedRepoHealth.broken,
        Map() => _listVerdict(json['sources']),
        _ => SuggestedRepoHealth.broken,
      },
      // Mangayomi indexes are JSON arrays; all-isNsfw is adult-only.
      // LNReader indexes are JSON arrays with no NSFW field at all,
      // so no proportion claim is made for them.
      SuggestedRepoFormat.mangayomi => _allFlagged(json, 'isNsfw')
          ? SuggestedRepoHealth.broken
          : _listVerdict(json),
      SuggestedRepoFormat.lnreader => _listVerdict(json),
      // Stremio manifest: an id plus at least one declared resource.
      // A manifest that now declares adult or configuration-required
      // no longer meets the curation gate (the static-data filter in
      // suggestedReposFor cannot see a live manifest change).
      SuggestedRepoFormat.stremio => switch (json) {
        Map() when _stremioGateFailed(json) =>
          SuggestedRepoHealth.broken,
        Map()
            when json['id'] is String &&
                (json['id'] as String).isNotEmpty =>
          _listVerdict(json['resources']),
        _ => SuggestedRepoHealth.broken,
      },
      _ => SuggestedRepoHealth.broken,
    };
  }

  /// CloudStream: repo.json must declare plugin lists AND its first
  /// plugin list must parse with at least one plugin. Proving only
  /// repo.json would call a repo healthy whose catalogue loads
  /// empty (the ronde-46 Vietnamese trap: repo.json fine,
  /// plugins.json malformed). Only the first list is fetched —
  /// index files only, never a `.cs3`.
  Future<SuggestedRepoHealth> _checkCloudStream(SuggestedRepo repo) async {
    final result = await _fetchJson(repo.url);
    if (result.health != null) return result.health!;
    final json = result.json;
    if (json is! Map) return SuggestedRepoHealth.broken;
    final lists = json['pluginLists'];
    if (lists is! List) return SuggestedRepoHealth.broken;
    if (lists.isEmpty) return SuggestedRepoHealth.unknown;
    if (lists.first is! String || (lists.first as String).isEmpty) {
      return SuggestedRepoHealth.broken;
    }
    final plugins = await _fetchJson(lists.first as String);
    if (plugins.health != null) return plugins.health!;
    final pluginList = plugins.json;
    if (pluginList is List &&
        pluginList.isNotEmpty &&
        pluginList.every(
          (plugin) =>
              plugin is Map &&
              plugin['tvTypes'] is List &&
              (plugin['tvTypes'] as List).contains('NSFW'),
        )) {
      // Every plugin NSFW-flagged: adult-only, criteria failed.
      return SuggestedRepoHealth.broken;
    }
    return _listVerdict(pluginList);
  }

  /// Aniyomi/Mihon store the repo base directory; the loader walks
  /// index.pb, index.json, index.min.json. Health walks the JSON
  /// forms first (a parseable array is the strongest proof, and
  /// index.min.json is the smallest), then index.pb. Healthy needs
  /// one proven form; broken needs every form definitively failed;
  /// any unknown form (429/timeout) with no proven form stays
  /// unknown, because that form might have answered.
  Future<SuggestedRepoHealth> _checkBaseIndex(SuggestedRepo repo) async {
    final base = repo.url.endsWith('/')
        ? repo.url.substring(0, repo.url.length - 1)
        : repo.url;
    var sawUnknown = false;
    for (final name in const ['index.min.json', 'index.json']) {
      final result = await _fetchJson('$base/$name');
      if (result.health == null) {
        if (_isNonEmptyList(result.json)) {
          return SuggestedRepoHealth.healthy;
        }
        // A reachable but empty/wrong-shape JSON index still tries
        // the next form, because a stub index.min.json beside a real
        // index.json is a known shape (Secozzi). An empty-but-valid
        // list is unknown, not broken, if nothing else proves more.
        if (result.json is List) sawUnknown = true;
        continue;
      }
      if (result.health == SuggestedRepoHealth.unknown) sawUnknown = true;
    }
    final pb = await _fetchBytes('$base/index.pb');
    if (pb == SuggestedRepoHealth.healthy) return pb;
    if (pb == SuggestedRepoHealth.unknown) sawUnknown = true;
    return sawUnknown
        ? SuggestedRepoHealth.unknown
        : SuggestedRepoHealth.broken;
  }

  /// index.pb is (gzip-)protobuf, not JSON: a 200 with a non-empty
  /// body that is not an HTML error page is the available proof.
  Future<SuggestedRepoHealth> _fetchBytes(String url) async {
    final host = Uri.tryParse(url)?.host ?? '';
    if (_cooledHosts.peek(host) == true) {
      return SuggestedRepoHealth.unknown;
    }
    final Response<List<int>> response;
    try {
      response = await _dio.get<List<int>>(url).timeout(requestTimeout);
    } on TimeoutException {
      return SuggestedRepoHealth.unknown;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == null) return SuggestedRepoHealth.unknown;
      return _classifyStatus(host, status);
    }
    final status = response.statusCode ?? 0;
    if (status != 200) return _classifyStatus(host, status);
    final bytes = response.data ?? const <int>[];
    if (bytes.isEmpty || bytes.first == 0x3C) {
      // Empty, or '<' — an HTML page wearing a 200.
      return SuggestedRepoHealth.broken;
    }
    return SuggestedRepoHealth.healthy;
  }
}
