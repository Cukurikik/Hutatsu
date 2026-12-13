import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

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
/// * Every fetch hop stays inside a public-https boundary: https
///   only, no userinfo, no non-default port, and no private, LAN,
///   loopback, link-local, or reserved host. That applies to the
///   curated index URL, to the CloudStream plugin-list URL taken
///   from `repo.json` (the one URL a suggested repo itself chooses),
///   and to every redirect hop — redirects are followed manually,
///   at most [defaultMaxRedirects], re-validating each target, so a
///   302 cannot walk the checker onto the LAN. Every curated
///   suggestion URL is https, so https-only costs no known repo
///   anything. A URL outside the boundary is never fetched and
///   reports [SuggestedRepoHealth.unknown]: a repo pointing at the
///   LAN is not proven dead, but it is not proven healthy either.
///   Bodies are read as a stream capped at [defaultMaxBodyBytes];
///   an oversize body is abandoned mid-read and also reports
///   unknown, never broken.
/// * Closing the suggestion surface cancels its check run (see
///   [SuggestedRepoHealthCheckToken]): no new fetch starts after
///   cancellation, including the next hop of a multi-fetch entry.
///   A fetch already in flight is not aborted — it may be shared
///   with another open surface — and a result it proves may still
///   enter the cache; a cancelled entry that proved nothing caches
///   nothing, so cancellation never poisons the cache with an
///   unknown.
/// Cancellation handle for one check run, owned by the suggestion
/// surface that started it. The surface cancels it when it closes
/// (dialog dismissed, panel disposed), so a long serial queue —
/// CloudStream's 47 entries on one host — stops starting new
/// fetches instead of running to completion for nobody.
final class SuggestedRepoHealthCheckToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

/// Internal control flow: the run was cancelled between fetch hops.
/// Never escapes the checker and never becomes a cached result.
final class _CheckCancelled implements Exception {
  const _CheckCancelled();
}

class SuggestedRepoHealthChecker {
  SuggestedRepoHealthChecker({
    Dio? dio,
    Clock? clock,
    this.ttl = defaultTtl,
    this.unknownTtl = defaultUnknownTtl,
    this.hostCooldown = defaultHostCooldown,
    this.requestTimeout = defaultRequestTimeout,
    this.maxConcurrentHosts = defaultMaxConcurrentHosts,
    this.maxBodyBytes = defaultMaxBodyBytes,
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

  /// Hard cap on one index/manifest/plugin-list body. Generous on
  /// purpose — the largest real indexes are a few megabytes, so
  /// 16 MiB bounds memory (three host queues at once) without
  /// refusing any plausible catalogue.
  static const int defaultMaxBodyBytes = 16 * 1024 * 1024;

  /// Redirect hops followed per fetch, each re-validated against
  /// the public-https boundary.
  static const int defaultMaxRedirects = 3;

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

  /// Cap on one fetched body; oversize reads as unknown.
  final int maxBodyBytes;

  final Dio _dio;
  final Clock _clock;
  late final MemoryCache<String, SuggestedRepoHealth> _cache;
  late final MemoryCache<String, bool> _cooledHosts;
  final SingleFlight<String, SuggestedRepoHealth?> _inFlight =
      SingleFlight();

  String _key(SuggestedRepo repo) =>
      suggestedRepoUrlKey(repo.format, repo.url);

  /// The fresh cached health of [repo], or null when it has not been
  /// checked within its TTL. Pure read: never fetches.
  SuggestedRepoHealth? peek(SuggestedRepo repo) => _cache.peek(_key(repo));

  /// Checks one suggestion, serving a fresh cached result without a
  /// fetch and sharing one in-flight check between concurrent
  /// callers for the same entry.
  Future<SuggestedRepoHealth> check(SuggestedRepo repo) async =>
      await _check(repo, null) ?? SuggestedRepoHealth.unknown;

  /// Like [check], but [token] cancellation between fetch hops
  /// yields null: nothing was proven and nothing is cached. The
  /// caller that started the shared in-flight check owns its token;
  /// a joiner whose own token is still live retries in [checkAll]
  /// instead of inheriting another surface's cancellation.
  Future<SuggestedRepoHealth?> _check(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token,
  ) {
    final cached = peek(repo);
    if (cached != null) return Future.value(cached);
    if (token?.isCancelled ?? false) return Future.value(null);
    return _inFlight.run(_key(repo), () async {
      final health = await _checkUncached(repo, token);
      if (health == null) return null;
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
  /// [token] cancels the run when the owning surface closes: no
  /// new fetch starts after cancellation and [onResult] stops
  /// firing for that run. Results already proven may still be in
  /// the cache for the next open.
  Future<void> checkAll(
    List<SuggestedRepo> repos, {
    void Function(SuggestedRepo repo, SuggestedRepoHealth health)? onResult,
    SuggestedRepoHealthCheckToken? token,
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
          if (token?.isCancelled ?? false) return;
          var health = await _check(repo, token);
          // A null with a live token means this run joined another
          // surface's in-flight check and that surface closed
          // mid-entry. Retry under this run's own token instead of
          // losing the entry; bounded so closing surfaces cannot
          // ping-pong one entry forever.
          var retries = 0;
          while (health == null &&
              !(token?.isCancelled ?? false) &&
              retries < 3) {
            retries++;
            health = await _check(repo, token);
          }
          if (health == null) {
            if (token?.isCancelled ?? false) return;
            continue;
          }
          if (token?.isCancelled ?? false) return;
          onResult?.call(repo, health);
        }
      }
    }

    final workers = maxConcurrentHosts < 1 ? 1 : maxConcurrentHosts;
    await Future.wait([
      for (var i = 0; i < workers && i < queues.length; i++) worker(),
    ]);
  }

  Future<SuggestedRepoHealth?> _checkUncached(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token,
  ) async {
    try {
      return switch (repo.format) {
        SuggestedRepoFormat.cloudstream =>
          await _checkCloudStream(repo, token),
        SuggestedRepoFormat.aniyomi ||
        SuggestedRepoFormat.mihon => await _checkBaseIndex(repo, token),
        _ => await _checkSingleIndex(repo, token),
      };
    } on _CheckCancelled {
      return null;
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
    SuggestedRepoHealthCheckToken? token,
  ) async {
    final result = await _fetchBounded(url, token);
    if (result.health != null) return (health: result.health, json: null);
    try {
      return (health: null, json: jsonDecode(utf8.decode(result.bytes!)));
    } on FormatException {
      return (health: SuggestedRepoHealth.broken, json: null);
    }
  }

  /// One bounded fetch: public-https boundary on the URL and on
  /// every redirect hop, host cooldown, streamed body capped at
  /// [maxBodyBytes]. Returns the body bytes on a proven 200, or
  /// the health state that stopped the check. A URL outside the
  /// boundary, an oversize body, and a redirect chain that leaves
  /// the boundary or runs too long are all unknown — refused by
  /// policy, not proven dead.
  Future<({SuggestedRepoHealth? health, List<int>? bytes})> _fetchBounded(
    String url,
    SuggestedRepoHealthCheckToken? token,
  ) async {
    var uri = Uri.tryParse(url);
    for (var hop = 0; ; hop++) {
      if (token?.isCancelled ?? false) throw const _CheckCancelled();
      if (uri == null || !_isPublicHttpsUrl(uri)) {
        return (health: SuggestedRepoHealth.unknown, bytes: null);
      }
      final host = uri.host;
      if (_cooledHosts.peek(host) == true) {
        return (health: SuggestedRepoHealth.unknown, bytes: null);
      }
      final Response<ResponseBody> response;
      try {
        response = await _dio
            .get<ResponseBody>(
              uri.toString(),
              options: Options(
                responseType: ResponseType.stream,
                // Redirects are followed by hand below so every
                // hop is re-validated; the transport following
                // them itself would bypass the boundary.
                followRedirects: false,
                // Statuses are classified here, never thrown.
                validateStatus: (_) => true,
              ),
            )
            .timeout(requestTimeout);
      } on TimeoutException {
        return (health: SuggestedRepoHealth.unknown, bytes: null);
      } on DioException catch (e) {
        // Timeout / connection failure proves nothing about the
        // repo. A status-bearing error is classified by its
        // status instead.
        final status = e.response?.statusCode;
        if (status == null) {
          return (health: SuggestedRepoHealth.unknown, bytes: null);
        }
        return (health: _classifyStatus(host, status), bytes: null);
      }
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        // The redirect body is never read.
        unawaited(response.data?.stream.listen((_) {}).cancel());
        final location = response.headers.value('location');
        if (location == null || hop >= defaultMaxRedirects) {
          return (health: SuggestedRepoHealth.unknown, bytes: null);
        }
        uri = uri.resolve(location);
        continue;
      }
      if (status != 200) {
        unawaited(response.data?.stream.listen((_) {}).cancel());
        return (health: _classifyStatus(host, status), bytes: null);
      }
      final body = response.data;
      if (body == null) {
        return (health: SuggestedRepoHealth.unknown, bytes: null);
      }
      final bytes = await _readCapped(body.stream);
      if (bytes == null) {
        // Oversize, stalled, or torn mid-body: unproven either way.
        return (health: SuggestedRepoHealth.unknown, bytes: null);
      }
      return (health: null, bytes: bytes);
    }
  }

  /// Reads [stream] up to [maxBodyBytes] within [requestTimeout].
  /// Null when the body exceeds the cap (abandoned mid-read, so
  /// memory stays bounded by the cap plus one chunk), stalls, or
  /// errors — all unknown, never broken.
  Future<List<int>?> _readCapped(Stream<Uint8List> stream) {
    final completer = Completer<List<int>?>();
    final builder = BytesBuilder(copy: false);
    late final StreamSubscription<Uint8List> subscription;
    final timer = Timer(requestTimeout, () {
      unawaited(subscription.cancel());
      if (!completer.isCompleted) completer.complete(null);
    });
    void finish(List<int>? value) {
      timer.cancel();
      if (!completer.isCompleted) completer.complete(value);
    }

    subscription = stream.listen(
      (chunk) {
        final room = maxBodyBytes + 1 - builder.length;
        if (chunk.length > room) {
          // Keep at most cap+1 bytes: enough to prove oversize,
          // never the whole hostile body.
          if (room > 0) builder.add(chunk.sublist(0, room));
          unawaited(subscription.cancel());
          finish(null);
          return;
        }
        builder.add(chunk);
        if (builder.length > maxBodyBytes) {
          unawaited(subscription.cancel());
          finish(null);
        }
      },
      onError: (Object _) => finish(null),
      onDone: () => finish(builder.takeBytes()),
      cancelOnError: true,
    );
    return completer.future;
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

  /// Every entry of an Aniyomi/Mihon JSON index NSFW-flagged, in
  /// either spelling the production parsers read.
  bool _indexAllNsfw(Object? json) =>
      json is List &&
      json.isNotEmpty &&
      json.every(
        (entry) =>
            entry is Map &&
            ((entry['nsfw'] is num && (entry['nsfw'] as num) != 0) ||
                entry['nsfw'] == true ||
                entry['contentWarning'] == 'CONTENT_WARNING_NSFW' ||
                entry['contentWarning'] == 'CONTENT_WARNING_MIXED'),
      );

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
  Future<SuggestedRepoHealth> _checkSingleIndex(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token,
  ) async {
    final result = await _fetchJson(repo.url, token);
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
  Future<SuggestedRepoHealth> _checkCloudStream(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token,
  ) async {
    final result = await _fetchJson(repo.url, token);
    if (result.health != null) return result.health!;
    final json = result.json;
    if (json is! Map) return SuggestedRepoHealth.broken;
    final lists = json['pluginLists'];
    if (lists is! List) return SuggestedRepoHealth.broken;
    if (lists.isEmpty) return SuggestedRepoHealth.unknown;
    if (lists.first is! String || (lists.first as String).isEmpty) {
      return SuggestedRepoHealth.broken;
    }
    // The plugin-list URL is chosen by repo.json, not by the
    // curation: _fetchBounded refuses anything outside the
    // public-https boundary (http, LAN/loopback host, odd port,
    // redirect off-boundary) without fetching it, as unknown.
    final plugins = await _fetchJson(lists.first as String, token);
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
  Future<SuggestedRepoHealth> _checkBaseIndex(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token,
  ) async {
    final base = repo.url.endsWith('/')
        ? repo.url.substring(0, repo.url.length - 1)
        : repo.url;
    var sawUnknown = false;
    var sawAllNsfw = false;
    for (final name in const ['index.min.json', 'index.json']) {
      final result = await _fetchJson('$base/$name', token);
      if (result.health == null) {
        if (_isNonEmptyList(result.json)) {
          // An index whose every entry is NSFW-flagged no longer
          // meets the suggestion criteria, exactly like the
          // Hutatsu/Mangayomi/CloudStream/Stremio gates. Both
          // spellings count: the legacy `nsfw` 0/1 int and the
          // modern `contentWarning` (NSFW and MIXED, matching the
          // production parser's 18+ filter). The other JSON form
          // still gets its chance — a stub index.min.json beside a
          // real index.json is a known shape — but index.pb below
          // cannot override it: the pb carries the same entries
          // and is not parsed, so it cannot prove a mixed index.
          if (_indexAllNsfw(result.json)) {
            sawAllNsfw = true;
            continue;
          }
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
    if (!sawAllNsfw) {
      final pb = await _fetchBytes('$base/index.pb', token);
      if (pb == SuggestedRepoHealth.healthy) return pb;
      if (pb == SuggestedRepoHealth.unknown) sawUnknown = true;
    }
    // No form proved healthy. Unknown only when some form might
    // still have answered healthy; an all-NSFW form with every
    // other form definitively failed is broken (criteria failed),
    // as is every form definitively failing.
    return sawUnknown
        ? SuggestedRepoHealth.unknown
        : SuggestedRepoHealth.broken;
  }

  /// index.pb is (gzip-)protobuf, not JSON: a 200 with a non-empty
  /// body that is not an HTML error page is the available proof.
  /// Its NSFW proportion cannot be proven without parsing the
  /// protobuf, so a pb-only repo makes no proportion claim — the
  /// JSON forms above are where that gate is proven.
  Future<SuggestedRepoHealth> _fetchBytes(
    String url,
    SuggestedRepoHealthCheckToken? token,
  ) async {
    final result = await _fetchBounded(url, token);
    if (result.health != null) return result.health!;
    final bytes = result.bytes!;
    if (bytes.isEmpty || bytes.first == 0x3C) {
      // Empty, or '<' — an HTML page wearing a 200.
      return SuggestedRepoHealth.broken;
    }
    return SuggestedRepoHealth.healthy;
  }
}

/// The public-https fetch boundary: https only, a real host, no
/// userinfo, no non-default port, and no private/LAN/loopback/
/// link-local/reserved host. Applied to the curated URL, the
/// repo-chosen CloudStream plugin-list URL, and every redirect
/// hop alike.
bool _isPublicHttpsUrl(Uri uri) {
  if (uri.scheme != 'https' || uri.host.isEmpty) return false;
  if (uri.userInfo.isNotEmpty) return false;
  if (uri.hasPort && uri.port != 443) return false;
  return !_isPrivateHost(uri.host);
}

/// Whether [host] names this device, the LAN, or a reserved range
/// rather than the public internet. IP literals are range-checked
/// (including IPv4-mapped IPv6); numeric spellings that are not a
/// clean dotted quad (single-integer, hex, octal-looking) are
/// refused outright, since resolvers disagree on what they mean.
/// Hostnames: `localhost`, `*.localhost`, mDNS `*.local`, and the
/// private-use `*.internal` / `*.home.arpa` suffixes.
bool _isPrivateHost(String host) {
  var name = host.toLowerCase();
  while (name.endsWith('.')) {
    name = name.substring(0, name.length - 1);
  }
  if (name.isEmpty) return true;
  if (name == 'localhost' ||
      name.endsWith('.localhost') ||
      name.endsWith('.local') ||
      name.endsWith('.internal') ||
      name.endsWith('.home.arpa')) {
    return true;
  }
  if (name.contains(':')) return _isPrivateIpv6(name);
  // inet_aton-style numeric spellings: every label decimal or
  // 0x-hex. A hostname label with plain letters is not numeric.
  final numericish = name
      .split('.')
      .every((label) => RegExp(r'^(0x[0-9a-f]+|[0-9]+)$').hasMatch(label));
  if (numericish) {
    final quad = _parseIpv4(name);
    // Not a clean dotted quad: refuse the ambiguous spelling.
    if (quad == null) return true;
    return _isPrivateIpv4(quad);
  }
  return false;
}

/// A clean dotted quad, or null: four decimal octets, no leading
/// zeros (the octal-looking spelling), each within 0–255.
List<int>? _parseIpv4(String text) {
  final parts = text.split('.');
  if (parts.length != 4) return null;
  final octets = <int>[];
  for (final part in parts) {
    if (part.isEmpty || part.length > 3) return null;
    if (part.length > 1 && part.startsWith('0')) return null;
    final value = int.tryParse(part);
    if (value == null || value > 255) return null;
    octets.add(value);
  }
  return octets;
}

bool _isPrivateIpv4(List<int> o) {
  final a = o[0], b = o[1];
  return a == 0 || // "this network" / unspecified
      a == 10 || // private
      a == 127 || // loopback
      (a == 100 && b >= 64 && b <= 127) || // CGNAT shared space
      (a == 169 && b == 254) || // link-local
      (a == 172 && b >= 16 && b <= 31) || // private
      (a == 192 && b == 0) || // IETF special registry /24s
      (a == 192 && b == 168) || // private
      (a == 198 && (b == 18 || b == 19)) || // benchmarking
      (a == 198 && b == 51) || // TEST-NET-2 documentation
      (a == 203 && b == 0) || // TEST-NET-3 documentation
      a >= 224; // multicast + reserved, incl. broadcast
}

/// Range-checks an IPv6 literal: unspecified, loopback, link-local
/// fe80::/10, site-local fec0::/10, unique-local fc00::/7,
/// multicast ff00::/8, documentation 2001:db8::/32, and the
/// IPv4-mapped/compatible forms by their embedded IPv4. An
/// unparseable literal is refused.
bool _isPrivateIpv6(String text) {
  var body = text;
  List<int>? embedded;
  final lastColon = body.lastIndexOf(':');
  final tail = body.substring(lastColon + 1);
  if (tail.contains('.')) {
    embedded = _parseIpv4(tail);
    if (embedded == null) return true;
    body = body.substring(0, lastColon + 1);
    // Two 16-bit groups come from the embedded quad.
    body = '${body}0:0';
  }
  final halves = body.split('::');
  if (halves.length > 2) return true;
  List<int>? parseGroups(String part) {
    if (part.isEmpty) return const [];
    final groups = <int>[];
    for (final piece in part.split(':')) {
      if (piece.isEmpty || piece.length > 4) return null;
      final value = int.tryParse(piece, radix: 16);
      if (value == null) return null;
      groups.add(value);
    }
    return groups;
  }

  final head = parseGroups(halves[0]);
  final rest = halves.length == 2 ? parseGroups(halves[1]) : const <int>[];
  if (head == null || rest == null) return true;
  final List<int> groups;
  if (halves.length == 2) {
    final missing = 8 - head.length - rest.length;
    if (missing < 1) return true;
    groups = [...head, ...List.filled(missing, 0), ...rest];
  } else {
    if (head.length != 8) return true;
    groups = head;
  }
  final first = groups[0];
  if (groups.every((g) => g == 0)) return true; // :: unspecified
  if (groups.take(7).every((g) => g == 0) && groups[7] == 1) {
    return true; // ::1 loopback
  }
  // IPv4-mapped ::ffff:a.b.c.d and compatible ::a.b.c.d.
  if (groups.take(5).every((g) => g == 0) &&
      (groups[5] == 0xffff || groups[5] == 0)) {
    final quad = embedded ??
        [groups[6] >> 8, groups[6] & 0xff, groups[7] >> 8, groups[7] & 0xff];
    return _isPrivateIpv4(quad);
  }
  if (first >= 0xfe80 && first <= 0xfebf) return true; // link-local
  if (first >= 0xfec0 && first <= 0xfeff) return true; // site-local
  if (first >= 0xfc00 && first <= 0xfdff) return true; // unique-local
  if (first >= 0xff00) return true; // multicast
  if (first == 0x2001 && groups[1] == 0x0db8) return true; // documentation
  return false;
}
