import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../core/async/single_flight.dart';
import '../../core/cache/memory_cache.dart';
import '../../core/network/network_client.dart';
import '../../core/time/clock.dart';
import 'suggested_repos.dart';
import '../../core/network/public_https_url.dart';
import '../../core/nuvio/nuvio_manifest.dart';
import '../../core/seanime/seanime_marketplace.dart';
import '../../core/shosetsu/shosetsu_index.dart';
import '../../core/shosetsu/shosetsu_repo_url.dart';
import '../../core/hayase/hayase_manifest.dart';
import '../../core/echo/echo_index.dart';
import '../../core/ireader/ireader_repo.dart';
import '../../core/kotatsu/kotatsu_repo.dart';
import '../../core/kotatsu/kotatsu_repo_url.dart';
import '../../core/aniyomi/aniyomi_repo.dart' show AniyomiRepo;
import '../../core/hutatsu_ext_a/hutatsu_ext_a_catalog.dart'
    show hutatsuExtABlacklistHosts;
import '../../core/hutatsu_ext_a/hutatsu_ext_a_url.dart'
    show hutatsuExtANormalizeHost;
import 'package:hutatsu/core/types/id_url_types.dart' show RepoUrl;

/// Honest availability of a suggested repository/addon, proven by
/// fetching its index/manifest only (ronde 48; distinct 429/blocked
/// states added by the managed-extension health round, 1.3).
///
/// * [healthy] — hidup: the index/manifest answered 200 and parsed
///   into the shape its loader needs, with at least one entry.
/// * [broken] — mati: the index/manifest definitively failed: a 4xx
///   HTTP status other than 401/403/429/451, a 200 body that is not
///   the expected shape, or an index/manifest that no longer meets
///   the suggestion criteria (a Stremio manifest now declaring adult
///   or configuration-required, an index whose every entry is
///   NSFW-flagged). The tile badges it; it is never silently removed
///   and adding it manually stays possible.
/// * [rateLimited] — the host answered 429, or is still inside the
///   cooldown a 429 started: the host is up and asking to be left
///   alone, which is neither broken nor unknown. No fetch is made
///   to a cooled host; [SuggestedRepoHealthChecker.retryAtFor]
///   reports when it may be tried again.
/// * [blocked] — blacklist: the host is on the owner's permanent
///   blacklist (animeindo.cloud, myanimeku.com, subdomains included)
///   and is never fetched at all, or the index/manifest answered
///   401/403/451 — the site is refusing this client, which per the
///   owner's rule is a block, not proof the repo is dead.
/// * [unknown] — health could not be proven either way: not checked
///   yet, a 5xx answer, a timeout, a network failure, or a
///   parseable but empty index (empty is not proof of death).
///   Unknown is never displayed as broken.
enum SuggestedRepoHealth { healthy, broken, rateLimited, blocked, unknown }

/// The `behaviorHints` a Stremio manifest actually declared, recorded
/// when a health check fetched that manifest (ronde 50). Every field
/// is nullable: a hint the manifest did not declare is null, which
/// proves nothing — it is never read as false. [resources] holds the
/// declared resource names for the same reason: proven function,
/// not a name guess.
class StremioManifestHints {
  const StremioManifestHints({
    this.adult,
    this.p2p,
    this.configurable,
    this.configurationRequired,
    this.resources = const [],
  });

  final bool? adult;
  final bool? p2p;
  final bool? configurable;
  final bool? configurationRequired;
  final List<String> resources;
}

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
///   [SuggestedRepoHealth.unknown]/[SuggestedRepoHealth.rateLimited]
///   result for [defaultUnknownTtl] (1h, so a transient failure is
///   retried sooner but a dead or rate-limiting host is not re-hit
///   on every tap; the host cooldown below still gates the fetch
///   itself when a 429 asked for longer). A fresh cached
///   result means zero fetches, including when the section reopens.
///   The cache is in-memory only: an app restart forgets it, which
///   the explicit tap makes acceptable — no background schedule
///   fetches anything on its own.
/// * At most [defaultMaxConcurrentHosts] hosts are checked at once
///   and entries on the same host are checked strictly one after
///   another, so one host never sees a burst from a check run.
/// * A 429 stops all further fetches to that host for
///   [defaultHostCooldown] (1h), or for the host's own
///   `Retry-After` when it asks for longer (capped at
///   [defaultMaxHostCooldown]); its remaining entries report
///   [SuggestedRepoHealth.rateLimited], never broken. A host on
///   the owner's blacklist is never fetched and reports
///   [SuggestedRepoHealth.blocked] from [peek] alone.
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
      // The ronde-50 directory checks entries one at a time from a
      // 557-entry list; the cache must hold those beside the curated
      // suggestions without evicting them.
      capacity: 1024,
      ttl: ttl,
      clock: _clock,
    );
    _hints = MemoryCache<String, StremioManifestHints>(
      capacity: 1024,
      ttl: ttl,
      clock: _clock,
    );
    _cooledHosts = MemoryCache<String, DateTime>(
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

  /// Ceiling on a `Retry-After` cooldown: a host asking for longer
  /// is left alone for this long, then re-proven by one fetch —
  /// an unbounded server-chosen silence would badge a repo
  /// rate-limited forever on a single answer.
  static const Duration defaultMaxHostCooldown = Duration(days: 7);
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
  late final MemoryCache<String, StremioManifestHints> _hints;
  /// Host -> the moment its 429 cooldown ends. The stored expiry
  /// is what [retryAtFor] reports; the cache TTL is the same
  /// duration, so a cooled host simply stops being present.
  late final MemoryCache<String, DateTime> _cooledHosts;
  final SingleFlight<String, SuggestedRepoHealth?> _inFlight =
      SingleFlight();

  String _key(SuggestedRepo repo) =>
      suggestedRepoUrlKey(repo.format, repo.url);

  /// The fresh cached health of [repo], or null when it has not been
  /// checked within its TTL. Pure read: never fetches. A repo on
  /// the owner's blacklist host reports
  /// [SuggestedRepoHealth.blocked] even unchecked — that is a
  /// standing fact, not a fetch result, and badging it needs no
  /// request to the blacklisted host.
  SuggestedRepoHealth? peek(SuggestedRepo repo) =>
      _isBlacklistedUrl(repo.url)
      ? SuggestedRepoHealth.blocked
      : _cache.peek(_key(repo));

  /// When [repo]'s host may be fetched again after a 429, or null
  /// when the host is not in cooldown. Pure read: never fetches.
  DateTime? retryAtFor(SuggestedRepo repo) {
    final host = Uri.tryParse(repo.url)?.host ?? '';
    if (host.isEmpty) return null;
    return _cooledHosts.peek(host);
  }

  /// Owner blacklist (animeindo.cloud / myanimeku.com) on the
  /// canonical host, subdomains included — the same set and
  /// normalisation the extension/plugin gates use. A host that
  /// does not normalise is not claimed blacklisted here: the
  /// public-https boundary refuses it as unknown instead, so a
  /// private/IP-literal repo is never mislabelled a blacklist hit.
  static bool _isBlacklistedHost(String host) {
    final normalized = hutatsuExtANormalizeHost(host);
    if (normalized == null) return false;
    return hutatsuExtABlacklistHosts.any(
      (b) => normalized == b || normalized.endsWith('.$b'),
    );
  }

  static bool _isBlacklistedUrl(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return host.isNotEmpty && _isBlacklistedHost(host);
  }

  /// Checks one suggestion, serving a fresh cached result without a
  /// fetch and sharing one in-flight check between concurrent
  /// callers for the same entry.
  Future<SuggestedRepoHealth> check(SuggestedRepo repo) async =>
      await _check(repo, null) ?? SuggestedRepoHealth.unknown;

  /// The fresh cached directory health of [repo], or null when it
  /// has not been checked within its TTL. Pure read: never fetches.
  SuggestedRepoHealth? peekDirectory(SuggestedRepo repo) =>
      _isBlacklistedUrl(repo.url)
      ? SuggestedRepoHealth.blocked
      : _cache.peek(_directoryKey(repo));

  /// The behaviorHints the last fetched manifest for [repo]
  /// declared, or null when no manifest has been fetched within the
  /// TTL. Pure read: never fetches.
  StremioManifestHints? peekStremioHints(SuggestedRepo repo) =>
      _hints.peek(_key(repo));

  /// Checks one ronde-50 directory entry, lazily, on the user's tap
  /// for that entry only — there is deliberately no check-all for
  /// the directory. Same politeness as [check] (TTL cache, host
  /// cooldown on 429, single-flight, public-https boundary), with
  /// one semantic difference: a manifest declaring `adult: true` or
  /// `configurationRequired: true` is available-but-flagged here,
  /// not broken. The directory badges and gates on the proven hints
  /// instead of hiding the entry as a failed suggestion. Results
  /// cache under a directory key so they can never poison the
  /// curated section's stricter verdict for the same URL; the
  /// recorded hints themselves are facts and are shared.
  Future<({SuggestedRepoHealth health, StremioManifestHints? hints})>
  checkDirectoryEntry(
    SuggestedRepo repo, {
    SuggestedRepoHealthCheckToken? token,
  }) async {
    final health =
        await _check(repo, token, directory: true) ??
        SuggestedRepoHealth.unknown;
    return (health: health, hints: peekStremioHints(repo));
  }

  String _directoryKey(SuggestedRepo repo) => 'directory:${_key(repo)}';

  /// Like [check], but [token] cancellation between fetch hops
  /// yields null: nothing was proven and nothing is cached. The
  /// caller that started the shared in-flight check owns its token;
  /// a joiner whose own token is still live retries in [checkAll]
  /// instead of inheriting another surface's cancellation.
  Future<SuggestedRepoHealth?> _check(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token, {
    bool directory = false,
  }) {
    final key = directory ? _directoryKey(repo) : _key(repo);
    final cached = _cache.peek(key);
    if (cached != null) return Future.value(cached);
    if (token?.isCancelled ?? false) return Future.value(null);
    return _inFlight.run(key, () async {
      final health = await _checkUncached(repo, token, directory: directory);
      if (health == null) return null;
      _cache.put(
        key,
        health,
        ttl:
            health == SuggestedRepoHealth.unknown ||
                health == SuggestedRepoHealth.rateLimited
            ? unknownTtl
            : ttl,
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
    SuggestedRepoHealthCheckToken? token, {
    bool directory = false,
  }) async {
    try {
      return switch (repo.format) {
        SuggestedRepoFormat.cloudstream =>
          await _checkCloudStream(repo, token),
        SuggestedRepoFormat.aniyomi ||
        SuggestedRepoFormat.mihon ||
        SuggestedRepoFormat.tsundoku => await _checkBaseIndex(repo, token),
        SuggestedRepoFormat.ireader => await _checkIReaderIndex(repo, token),
        SuggestedRepoFormat.kotatsu => await _checkKotatsuIndex(repo, token),
        SuggestedRepoFormat.shosetsu => await _checkShosetsuIndex(repo, token),
        _ => await _checkSingleIndex(repo, token, directory: directory),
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
      // Blacklist first, before the public-https boundary and
      // before any fetch: a blacklisted host (the curated URL, a
      // redirect target, or a plugin-list URL repo.json chose) is
      // never requested, whatever scheme it arrived with.
      if (uri != null && uri.host.isNotEmpty && _isBlacklistedHost(uri.host)) {
        return (health: SuggestedRepoHealth.blocked, bytes: null);
      }
      if (uri == null || !isPublicHttpsUrl(uri)) {
        return (health: SuggestedRepoHealth.unknown, bytes: null);
      }
      final host = uri.host;
      if (_cooledHosts.peek(host) != null) {
        // Still inside a 429 cooldown: proven rate-limited, and
        // the host is left alone until it expires.
        return (health: SuggestedRepoHealth.rateLimited, bytes: null);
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
        return (
          health: _classifyStatus(
            host,
            status,
            retryAfter: e.response?.headers.value('retry-after'),
          ),
          bytes: null,
        );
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
        return (
          health: _classifyStatus(
            host,
            status,
            retryAfter: response.headers.value('retry-after'),
          ),
          bytes: null,
        );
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

  SuggestedRepoHealth _classifyStatus(
    String host,
    int status, {
    String? retryAfter,
  }) {
    if (status == 429) {
      // Rate-limited: leave the host alone for the cooldown (the
      // host's own Retry-After when it asks for longer) and report
      // rateLimited — 429 proves the host is up, not broken.
      final cooldown = _cooldownFor(retryAfter);
      _cooledHosts.put(host, _clock.now().add(cooldown), ttl: cooldown);
      return SuggestedRepoHealth.rateLimited;
    }
    if (status == 401 || status == 403 || status == 451) {
      // The site is refusing this client (bot wall, auth wall, or
      // legal block): per the owner's rule a blocking site is
      // blacklisted, not retried and not called dead.
      return SuggestedRepoHealth.blocked;
    }
    if (status >= 500) {
      // A server error is transient until proven otherwise (the
      // ronde-47 502 candidates); it never badges a repo broken.
      return SuggestedRepoHealth.unknown;
    }
    return SuggestedRepoHealth.broken;
  }

  /// Cooldown for one 429: [hostCooldown] is the floor, a longer
  /// `Retry-After` (delta-seconds or HTTP-date) is honoured up to
  /// [defaultMaxHostCooldown]. A missing, malformed, past, or
  /// shorter value never shortens the floor — politeness is not
  /// negotiable downwards by a broken header.
  Duration _cooldownFor(String? retryAfter) {
    final asked = _parseRetryAfter(retryAfter);
    if (asked == null || asked <= hostCooldown) return hostCooldown;
    return asked > defaultMaxHostCooldown ? defaultMaxHostCooldown : asked;
  }

  Duration? _parseRetryAfter(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final seconds = int.tryParse(trimmed);
    if (seconds != null) {
      if (seconds <= 0) return null;
      // Cap before constructing the Duration: an absurd
      // delta-seconds would overflow its microsecond count and
      // wrap negative, silently dropping the cooldown.
      if (seconds > defaultMaxHostCooldown.inSeconds) {
        return defaultMaxHostCooldown;
      }
      return Duration(seconds: seconds);
    }
    final date = _parseHttpDate(trimmed);
    if (date == null) return null;
    final delta = date.difference(_clock.now());
    return delta <= Duration.zero ? null : delta;
  }

  /// RFC 1123 HTTP-date (`Wed, 21 Oct 2015 07:28:00 GMT`), parsed
  /// by hand so no dart:io dependency reaches this checker.
  /// Anything else is malformed and returns null.
  static DateTime? _parseHttpDate(String value) {
    final match = RegExp(
      r'^[A-Za-z]{3}, (\d{2}) ([A-Za-z]{3}) (\d{4}) '
      r'(\d{2}):(\d{2}):(\d{2}) GMT$',
    ).firstMatch(value);
    if (match == null) return null;
    const months = {
      'Jan': 1,
      'Feb': 2,
      'Mar': 3,
      'Apr': 4,
      'May': 5,
      'Jun': 6,
      'Jul': 7,
      'Aug': 8,
      'Sep': 9,
      'Oct': 10,
      'Nov': 11,
      'Dec': 12,
    };
    final month = months[match.group(2)];
    if (month == null) return null;
    final day = int.parse(match.group(1)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    final second = int.parse(match.group(6)!);
    if (day < 1 || day > 31 || hour > 23 || minute > 59 || second > 60) {
      return null;
    }
    return DateTime.utc(
      int.parse(match.group(3)!),
      month,
      day,
      hour,
      minute,
      second,
    );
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

  SuggestedRepoHealth _stremioVerdict(
    SuggestedRepo repo,
    Object? json, {
    required bool directory,
  }) {
    if (json is! Map) return SuggestedRepoHealth.broken;
    _recordStremioHints(repo, json);
    if (!directory && _stremioGateFailed(json)) {
      return SuggestedRepoHealth.broken;
    }
    final id = json['id'];
    if (id is! String || id.isEmpty) return SuggestedRepoHealth.broken;
    return _listVerdict(json['resources']);
  }

  /// Records the hints a fetched manifest declared. Only boolean
  /// declarations count: a missing or non-boolean hint stays null
  /// (undeclared, never false). Resource entries may be strings or
  /// objects with a name; both spellings are recorded.
  void _recordStremioHints(SuggestedRepo repo, Map<dynamic, dynamic> json) {
    final hints = json['behaviorHints'];
    bool? hint(String name) =>
        hints is Map && hints[name] is bool ? hints[name] as bool : null;
    final resources = <String>[];
    final declared = json['resources'];
    if (declared is List) {
      for (final resource in declared) {
        if (resource is String) {
          resources.add(resource);
        } else if (resource is Map && resource['name'] is String) {
          resources.add(resource['name'] as String);
        }
      }
    }
    _hints.put(
      _key(repo),
      StremioManifestHints(
        adult: hint('adult'),
        p2p: hint('p2p'),
        configurable: hint('configurable'),
        configurationRequired: hint('configurationRequired'),
        resources: List.unmodifiable(resources),
      ),
    );
  }

  /// Formats whose suggestion URL is the index/manifest itself.
  Future<SuggestedRepoHealth> _checkSingleIndex(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token, {
    bool directory = false,
  }) async {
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
      // suggestedReposFor cannot see a live manifest change), so a
      // curated suggestion reads broken. A directory entry reads
      // available instead and is badged/gated on the recorded hints
      // (see checkDirectoryEntry). Either way the declared hints are
      // recorded as proven facts for the directory badges.
      SuggestedRepoFormat.stremio => _stremioVerdict(
        repo,
        json,
        directory: directory,
      ),
      // Nuvio manifest: {scrapers: [...]} with at least one
      // usable scraper — id present and filename resolving inside
      // the public-https boundary, the same bar addRepo applies,
      // so health never calls a repo healthy that adding would
      // reject as having no usable scrapers. An empty list proves
      // nothing (unknown); a Stremio addon manifest here
      // (resources, no scrapers) is the wrong format (broken).
      // Scraper JS itself is never fetched for health.
      SuggestedRepoFormat.nuvio => switch (json) {
        Map() when json['scrapers'] is List =>
          _nuvioScrapersVerdict(repo.url, json['scrapers'] as List),
        _ => SuggestedRepoHealth.broken,
      },
      // Seanime marketplace: a JSON array with at least one
      // supported (online-stream/manga) entry whose manifest
      // URI is public-https — the same bar addRepo applies. An
      // array of only torrent/plugin/custom-source entries is
      // broken for Hutatsu, however alive the index is; empty
      // proves nothing (unknown). Manifests are never fetched
      // for health: fetching one downloads code.
      SuggestedRepoFormat.seanime => switch (json) {
        List() when json.isEmpty => SuggestedRepoHealth.unknown,
        List() =>
          parseSeanimeMarketplace(json).extensions.isNotEmpty
              ? SuggestedRepoHealth.healthy
              : SuggestedRepoHealth.broken,
        _ => SuggestedRepoHealth.broken,
      },
      // Hayase index: a JSON array with at least one torrent
      // extension whose code URL is public-https — the same
      // bar addRepo applies. An NZB/subtitle/WebSeed-only
      // index is broken for Hutatsu; empty proves nothing.
      // Extension JS is never fetched for health.
      SuggestedRepoFormat.hayase => switch (json) {
        List() when json.isEmpty => SuggestedRepoHealth.unknown,
        List() =>
          parseHayaseIndex(json, repoUrl: repo.url).extensions.isNotEmpty
              ? SuggestedRepoHealth.healthy
              : SuggestedRepoHealth.broken,
        _ => SuggestedRepoHealth.broken,
      },
      // Echo index: a JSON array with at least one usable
      // music extension — the same bar addRepo applies. An
      // index of only lyrics/tracker/misc is broken for
      // Hutatsu; empty proves nothing. Extension APKs are
      // never fetched for health.
      SuggestedRepoFormat.echo => switch (json) {
        List() when json.isEmpty => SuggestedRepoHealth.unknown,
        List() =>
          parseEchoIndex(json).extensions.isNotEmpty
              ? SuggestedRepoHealth.healthy
              : SuggestedRepoHealth.broken,
        _ => SuggestedRepoHealth.broken,
      },
      _ => SuggestedRepoHealth.broken,
    };
  }

  SuggestedRepoHealth _nuvioScrapersVerdict(
    String manifestUrl,
    List<dynamic> scrapers,
  ) {
    if (scrapers.isEmpty) return SuggestedRepoHealth.unknown;
    final usable = scrapers.any(
      (scraper) =>
          scraper is Map &&
          scraper['id'] is String &&
          (scraper['id'] as String).trim().isNotEmpty &&
          scraper['filename'] is String &&
          resolveNuvioCodeUrl(
                manifestUrl,
                (scraper['filename'] as String).trim(),
              ) !=
              null,
    );
    return usable
        ? SuggestedRepoHealth.healthy
        : SuggestedRepoHealth.broken;
  }

  /// Shosetsu: the suggestion URL is the repo base directory,
  /// so health fetches `<base>/index.json` only — never a
  /// script or library Lua. Healthy means the index parses
  /// with at least one usable script (the same bar addRepo
  /// applies); an empty scripts list proves nothing (unknown);
  /// a wrong shape or no usable script is broken.
  Future<SuggestedRepoHealth> _checkShosetsuIndex(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token,
  ) async {
    final result = await _fetchJson(shosetsuIndexUrl(repo.url), token);
    if (result.health != null) return result.health!;
    final json = result.json;
    if (json is Map && json['scripts'] is List && (json['scripts'] as List).isEmpty) {
      return SuggestedRepoHealth.unknown;
    }
    try {
      final index = parseShosetsuIndex(
        jsonEncode(json),
        repoBaseUrl: repo.url,
      );
      return index.scripts.isNotEmpty
          ? SuggestedRepoHealth.healthy
          : SuggestedRepoHealth.broken;
    } on ShosetsuFormatException {
      return SuggestedRepoHealth.broken;
    }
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
  /// IReader health (ronde 54): fetch `index.min.json` only — no
  /// APK, no other index form — and prove at least one installable,
  /// non-NSFW IReader-shaped entry. An index of only foreign-shaped
  /// or all-NSFW entries is broken, not healthy; empty/429/5xx and
  /// transport failures stay unknown via [_fetchJson] classification.
  Future<SuggestedRepoHealth> _checkIReaderIndex(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token,
  ) async {
    final base = AniyomiRepo.normalizeBase(RepoUrl(repo.url));
    final result = await _fetchJson('$base/index.min.json', token);
    if (result.health != null) return result.health!;
    if (result.json is! List) return SuggestedRepoHealth.broken;
    final entries = IReaderRepo.parseIndex(
      jsonEncode(result.json),
      repoBaseUrl: RepoUrl(base),
    );
    if (entries.isEmpty) {
      return (result.json as List).isEmpty
          ? SuggestedRepoHealth.unknown
          : SuggestedRepoHealth.broken;
    }
    final usable = entries.where(
      (e) => IReaderRepo.isInstallableEntry(e) && !e.nsfw,
    );
    return usable.isNotEmpty
        ? SuggestedRepoHealth.healthy
        : SuggestedRepoHealth.broken;
  }

  /// Kotatsu health (ronde 57): fetch `index.min.json` only.
  /// Healthy needs the supported classic plugin shape with at
  /// least one clean manga source; a site catalogue, a
  /// parsers-v1 bundle, an all-NSFW index or a foreign shape
  /// is broken, never healthy-by-nonempty-JSON.
  Future<SuggestedRepoHealth> _checkKotatsuIndex(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token,
  ) async {
    final base = kotatsuRepoBaseUrl(repo.url);
    final result = await _fetchJson('$base/index.min.json', token);
    if (result.health != null) return result.health!;
    try {
      final entries = KotatsuRepo.parseIndex(
        jsonEncode(result.json),
        repoBaseUrl: RepoUrl(base),
      );
      final usable = entries.any(
        (e) => e.sources.any((s) => !s.novel && !s.nsfw),
      );
      return usable
          ? SuggestedRepoHealth.healthy
          : SuggestedRepoHealth.broken;
    } on KotatsuUnsupportedIndex {
      return SuggestedRepoHealth.broken;
    }
  }

  Future<SuggestedRepoHealth> _checkBaseIndex(
    SuggestedRepo repo,
    SuggestedRepoHealthCheckToken? token,
  ) async {
    final base = repo.url.endsWith('/')
        ? repo.url.substring(0, repo.url.length - 1)
        : repo.url;
    var sawUnknown = false;
    var sawRateLimited = false;
    var sawBlocked = false;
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
      if (result.health == SuggestedRepoHealth.rateLimited) {
        sawRateLimited = true;
      }
      if (result.health == SuggestedRepoHealth.blocked) sawBlocked = true;
    }
    if (!sawAllNsfw) {
      final pb = await _fetchBytes('$base/index.pb', token);
      if (pb == SuggestedRepoHealth.healthy) return pb;
      if (pb == SuggestedRepoHealth.unknown) sawUnknown = true;
      if (pb == SuggestedRepoHealth.rateLimited) sawRateLimited = true;
      if (pb == SuggestedRepoHealth.blocked) sawBlocked = true;
    }
    // No form proved healthy. A 429 anywhere wins: the host asked
    // to be left alone, and a later retry may still prove a form
    // healthy — calling it blocked/broken now would overclaim.
    // Next a proven block (401/403/451/blacklist on some form, no
    // form healthy), then unknown when some form might still have
    // answered healthy; an all-NSFW form with every other form
    // definitively failed is broken (criteria failed), as is
    // every form definitively failing.
    if (sawRateLimited) return SuggestedRepoHealth.rateLimited;
    if (sawBlocked) return SuggestedRepoHealth.blocked;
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
