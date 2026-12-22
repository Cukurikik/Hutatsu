import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:hive/hive.dart';

import '../async/serial_queue.dart';
import '../async/single_flight.dart';
import '../hive/safe_box.dart';
import '../network/bounded_stream.dart';
import '../network/network_client.dart';
import '../network/public_https_url.dart';
import '../time/clock.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// Persistent cache for extension-repository index/manifest bodies
/// (ronde 55): one shared store for every ecosystem whose index is
/// fetched in Dart, replacing the old split where some catalogues
/// survived a restart (native, CloudStream, Nuvio, SeAnime) and
/// others were re-fetched from scratch on every screen open
/// (Aniyomi/Mihon/Tsundoku/IReader, Mangayomi, LNReader) and
/// Stremio manifests lived only in memory for 15 minutes.
///
/// Semantics, locked by `test/core/cache/index_cache_test.dart`:
///
/// * Freshness is a per-kind TTL with an EXCLUSIVE boundary (the
///   `MemoryCache` ronde-37 / health ronde-48 pattern): fresh iff
///   `0 <= age < ttl`; exactly at the TTL the entry is stale, and a
///   `fetchedAt` in the future (device clock moved backwards) is
///   stale too, never fresh forever. All ages come from the
///   injected [Clock] (ronde 36).
/// * Stale is not discarded. A stale entry is served when its
///   refresh fails (offline, 5xx, 429, timeout, oversize body, or
///   a 200 body that fails validation), so a catalogue that was
///   readable yesterday never renders as an empty repo today.
///   A proven-gone status (404/410) is reported on the stale
///   result so multi-file callers may fall through to their next
///   index file instead of serving the stale one forever.
/// * A body is stored only AFTER the caller's validator accepts
///   it, so a broken/empty index can never overwrite a good one.
///   Validation is the caller's real parser: integrity fields
///   (`signingKey`, hashes) round-trip inside the stored body
///   exactly as the index declared them, so the DEX trust gate
///   (ronde 52) sees the same evidence from cache as from the wire.
/// * Conditional requests: `ETag`/`Last-Modified` are stored per
///   exact file URL and sent back verbatim (`If-None-Match`,
///   including weak `W/` validators; `If-Modified-Since`). A 304
///   keeps the stored body byte-for-byte, does not re-validate it,
///   and restarts the TTL. Validators are never sent to a
///   different URL (mirrors keep separate validators) and are not
///   stored when a redirect landed on a different final URL.
/// * Politeness (ronde 48 discipline, now shared): at most
///   [IndexCache.defaultMaxConcurrent] fetches at once, strictly
///   serial per host across ecosystems, one in-flight fetch per
///   entry ([SingleFlight]), a 429 cools the whole host down for
///   `max(Retry-After, 1h)` capped at 24h, and any other failure
///   is negative-cached for [IndexCache.defaultNegativeTtl] so a
///   dead host is not hammered on every screen open. An explicit
///   user refresh (`force`) bypasses the TTL and the negative
///   cache but never a 429 cooldown. There is no retry loop: one
///   attempt per call (plus the single unconditional retry when a
///   server answers 304 to a request that had no cached body).
/// * Privacy: the storage key is a SHA-256 hash of
///   ecosystem + URL, and the stored value contains no URL at
///   all, so a configured manifest URL carrying a token segment
///   (ronde 50) never lands on disk in this box. Nothing here is
///   logged. The box is device-local cache: it is excluded from
///   backups and a restore never imports it.
/// * The cache is global (one fetch serves every profile, the
///   files themselves are device-global); ownership stays with
///   `ProfileSources` and callers must not derive repo lists from
///   cache contents.
enum IndexCacheFreshness {
  /// Served from cache inside its TTL; zero requests were made.
  fresh,

  /// The server answered 304; the stored body is unchanged and
  /// its TTL restarted.
  revalidated,

  /// A 200 body was fetched, validated and stored.
  fetched,

  /// The stored body was served because refreshing it failed or
  /// was suppressed (negative cache / host cooldown). Honest
  /// stale: callers label it, never present it as current.
  stale,
}

/// One index body plus how current it is proven to be.
class IndexCacheResult {
  const IndexCacheResult({
    required this.bytes,
    required this.freshness,
    required this.fetchedAt,
    this.errorStatus,
  });

  final List<int> bytes;
  final IndexCacheFreshness freshness;

  /// When this body was proven current (fetch or 304), from the
  /// cache clock. For a stale result this is the old proof time.
  final DateTime fetchedAt;

  /// HTTP status that stopped the refresh, when the server gave
  /// one (404/410 = proven gone, 429 = rate-limited). Null for
  /// network failures and suppressed refreshes.
  final int? errorStatus;

  bool get isStale => freshness == IndexCacheFreshness.stale;
  bool get fromCache => freshness != IndexCacheFreshness.fetched;
  String get text => utf8.decode(bytes);
}

/// A fetch outcome as the cache needs it: status and headers are
/// inspected, never thrown, so 304/429/404 classify here.
class IndexFetchResponse {
  const IndexFetchResponse({
    required this.status,
    required this.bytes,
    this.headers = const {},
    this.finalUrl,
  });

  final int status;
  final List<int> bytes;

  /// Lower-cased header names, values joined as HTTP does.
  final Map<String, String> headers;

  /// Where redirects actually landed, when the transport knows.
  /// A validator is stored only when this equals the requested
  /// URL (or is unknown, for transports that do not redirect).
  final Uri? finalUrl;

  String? header(String name) => headers[name.toLowerCase()];
}

/// Fetches [url] with conditional [headers] (possibly empty).
/// Implementations must return non-2xx statuses instead of
/// throwing for them; transport failures may throw.
typedef IndexFetcher =
    Future<IndexFetchResponse> Function(Uri url, Map<String, String> headers);

/// A refresh failure with no cached body to fall back on. Carries
/// no URL: index URLs can carry configuration tokens.
class IndexCacheException implements Exception {
  const IndexCacheException(this.message, {this.status});

  final String message;
  final int? status;

  @override
  String toString() => 'IndexCacheException: $message';
}

/// Freshness TTLs per index kind (ronde 55). The numbers follow
/// the ronde-48 health TTLs and the daily auto-update throttle:
/// small JS manifests change often, DEX indexes are large, a
/// Stremio manifest is one add-on's whole contract.
abstract final class IndexCacheTtl {
  /// Native `{sources:[...]}`, Mangayomi per-kind arrays,
  /// LNReader `plugins.min.json`, Nuvio manifest, SeAnime
  /// marketplace/manifest.
  static const Duration jsIndex = Duration(hours: 6);

  /// Aniyomi/Mihon/Tsundoku `index.pb|json|min.json`, IReader
  /// legacy index, CloudStream repo unit.
  static const Duration dexIndex = Duration(hours: 12);

  /// One installed Stremio add-on's `manifest.json`.
  static const Duration stremioManifest = Duration(hours: 24);
}

class _Entry {
  const _Entry({
    this.bytes,
    this.etag,
    this.lastModified,
    this.fetchedAtMs = 0,
    this.failedAtMs,
  });

  final List<int>? bytes;
  final String? etag;
  final String? lastModified;
  final int fetchedAtMs;
  final int? failedAtMs;

  bool get hasBody => bytes != null && bytes!.isNotEmpty;
}

class IndexCache {
  IndexCache({
    Clock? clock,
    IndexFetcher? fetcher,
    String? boxName,
    this.maxEntries = defaultMaxEntries,
    this.maxBodyBytes = defaultMaxBodyBytes,
    this.negativeTtl = defaultNegativeTtl,
    this.maxConcurrent = defaultMaxConcurrent,
  }) : _clock = clock ?? const SystemClock(),
       _fetcher = fetcher,
       _boxName = boxName ?? IndexCache.boxName;

  /// Hive box for index bodies. Device-local cache, excluded
  /// from backups (see the drift guard in the settings-backup
  /// test): restoring another device's index cache would import
  /// freshness claims — and, for configured manifests, evidence
  /// about URLs that must stay in secure storage.
  static const String boxName = 'index_cache';

  static const Duration defaultNegativeTtl = Duration(hours: 1);
  static const Duration defaultHostCooldown = Duration(hours: 1);
  static const Duration maxHostCooldown = Duration(hours: 24);
  static const int defaultMaxConcurrent = 3;
  static const int defaultMaxEntries = 128;

  /// Hard cap on one stored index body, matching the ronde-48
  /// health cap: the largest real indexes are a few megabytes.
  static const int defaultMaxBodyBytes = 16 * 1024 * 1024;

  /// The process-wide cache every ecosystem shares, so a fetch
  /// proven on one surface is fresh on every other and the
  /// per-host serial queue spans ecosystems. Tests construct
  /// their own instance over a temporary box.
  static final IndexCache shared = IndexCache();

  /// Opens the shared box. Called once from the injector; until
  /// then (unit tests that never initialise it) [getOrFetch]
  /// degrades to a direct validated fetch with no storage, which
  /// is exactly the pre-ronde-55 behaviour those tests lock.
  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<dynamic>(boxName);
    }
  }

  final Clock _clock;
  final IndexFetcher? _fetcher;
  final String _boxName;
  final int maxEntries;
  final int maxBodyBytes;
  final Duration negativeTtl;
  final int maxConcurrent;

  /// Bumped by [purgeAll]: a fetch that started under the
  /// previous profile must neither store its body nor serve a
  /// stale one after the purge lands.
  int _purgeGeneration = 0;

  final SingleFlight<String, IndexCacheResult> _flights = SingleFlight();
  final Map<String, SerialQueue> _hostQueues = {};
  final Map<String, IndexCacheFreshness> _repoStatus = {};
  var _running = 0;
  final List<Completer<void>> _waiters = [];

  bool get isOpen => Hive.isBoxOpen(_boxName);

  Box<dynamic> get _box => Hive.box<dynamic>(_boxName);

  Clock get clock => _clock;

  static String _hash(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  static String _entryKey(String ecosystem, Uri url) =>
      'i:${_hash('v1\u0000$ecosystem\u0000$url')}';

  static String _cooldownKey(String host) =>
      'cd:${_hash('v1\u0000${host.toLowerCase()}')}';

  static String _metaKey(String name) => 'm:${_hash('v1\u0000$name')}';

  _Entry? _read(String key) {
    if (!isOpen) return null;
    final raw = _box.get(key);
    if (raw == null) return null;
    try {
      if (raw is! Map || raw['v'] != 1) throw const FormatException('schema');
      final body = raw['body'];
      final fetchedAt = raw['fetchedAt'];
      final failedAt = raw['failedAt'];
      return _Entry(
        bytes: body is String && body.isNotEmpty
            ? base64Decode(body)
            : null,
        etag: raw['etag'] is String ? raw['etag'] as String : null,
        lastModified: raw['lastModified'] is String
            ? raw['lastModified'] as String
            : null,
        fetchedAtMs: fetchedAt is num ? fetchedAt.toInt() : 0,
        failedAtMs: failedAt is num ? failedAt.toInt() : null,
      );
    } catch (_) {
      // One corrupt entry is dropped and re-fetched; it must not
      // crash the surface or poison other repos.
      unawaited(_box.delete(key));
      return null;
    }
  }

  Future<void> _write(String key, _Entry entry, {int? generation}) async {
    if (!isOpen) return;
    if (generation != null && generation != _purgeGeneration) return;
    await _box.put(key, {
      'v': 1,
      if (entry.bytes != null) 'body': base64Encode(entry.bytes!),
      if (entry.etag != null) 'etag': entry.etag,
      if (entry.lastModified != null) 'lastModified': entry.lastModified,
      'fetchedAt': entry.fetchedAtMs,
      if (entry.failedAtMs != null) 'failedAt': entry.failedAtMs,
    });
    await _evictExcess(keep: key);
  }

  Future<void> _evictExcess({required String keep}) async {
    if (!isOpen || maxEntries <= 0) return;
    final entries = <(String, int)>[];
    for (final key in _box.keys) {
      if (key is! String || !key.startsWith('i:')) continue;
      final raw = _box.get(key);
      final fetchedAt = raw is Map && raw['fetchedAt'] is num
          ? (raw['fetchedAt'] as num).toInt()
          : 0;
      entries.add((key, fetchedAt));
    }
    if (entries.length <= maxEntries) return;
    // Stable only: equal age evicts in box order, as before.
    final ordered = stableSorted(entries, (a, b) => a.$2.compareTo(b.$2));
    var excess = ordered.length - maxEntries;
    for (final (key, _) in ordered) {
      if (excess <= 0) break;
      if (key == keep) continue;
      await _box.delete(key);
      excess--;
    }
  }

  bool _isFresh(_Entry entry, Duration ttl, DateTime now) {
    if (!entry.hasBody) return false;
    final ageMs = now.millisecondsSinceEpoch - entry.fetchedAtMs;
    return ageMs >= 0 && ageMs < ttl.inMilliseconds;
  }

  bool _negativeFresh(_Entry entry, DateTime now) {
    final failedAt = entry.failedAtMs;
    if (failedAt == null) return false;
    final ageMs = now.millisecondsSinceEpoch - failedAt;
    return ageMs >= 0 && ageMs < negativeTtl.inMilliseconds;
  }

  /// When [host]'s 429 cooldown ends, or null when it is not
  /// cooled. Also used by the native CloudStream check, whose
  /// fetch cannot go through this cache.
  DateTime? hostCooldownUntil(String host) {
    if (!isOpen) return null;
    final raw = _box.get(_cooldownKey(host));
    if (raw is! num) return null;
    final until = DateTime.fromMillisecondsSinceEpoch(raw.toInt());
    return _clock.now().isBefore(until) ? until : null;
  }

  /// Records a 429 for [host]: cooldown is
  /// `max(retryAfter, 1h)` capped at 24h (ronde 48, plus the
  /// `Retry-After` the server actually asked for).
  Future<void> recordHostRateLimited(String host, {Duration? retryAfter}) {
    var cooldown = retryAfter ?? defaultHostCooldown;
    if (cooldown < defaultHostCooldown) cooldown = defaultHostCooldown;
    if (cooldown > maxHostCooldown) cooldown = maxHostCooldown;
    if (!isOpen) return Future<void>.value();
    final until = _clock.now().add(cooldown);
    return _box.put(_cooldownKey(host), until.millisecondsSinceEpoch);
  }

  /// Parses a `Retry-After` header: delta-seconds or HTTP-date.
  /// Null when absent or unparseable (the 1h default applies).
  Duration? parseRetryAfter(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    final seconds = int.tryParse(trimmed);
    if (seconds != null) {
      return seconds <= 0 ? Duration.zero : Duration(seconds: seconds);
    }
    final date = _parseHttpDate(trimmed);
    if (date == null) return null;
    final delta = date.difference(_clock.now().toUtc());
    return delta.isNegative ? Duration.zero : delta;
  }

  static const _months = {
    'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
    'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
  };

  static DateTime? _parseHttpDate(String value) {
    // IMF-fixdate: Wed, 21 Oct 2015 07:28:00 GMT
    final match = RegExp(
      r'^\w{3}, (\d{2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$',
    ).firstMatch(value);
    if (match == null) return null;
    final month = _months[match.group(2)];
    if (month == null) return null;
    return DateTime.utc(
      int.parse(match.group(3)!),
      month,
      int.parse(match.group(1)!),
      int.parse(match.group(4)!),
      int.parse(match.group(5)!),
      int.parse(match.group(6)!),
    );
  }

  /// The stored proof time for one index, without fetching.
  /// Null when nothing (or only a failure tombstone) is stored.
  DateTime? peekFetchedAt(String ecosystem, Uri url) {
    final entry = _read(_entryKey(ecosystem, url));
    if (entry == null || !entry.hasBody) return null;
    return DateTime.fromMillisecondsSinceEpoch(entry.fetchedAtMs);
  }

  /// Records how current a whole repo's index proved to be, for
  /// surfaces that only receive parsed entries from a fetch
  /// helper (the DEX family). In-memory only: it describes the
  /// last fetch in this process, not a stored claim.
  void recordRepoStatus(
    String ecosystem,
    String repoKey,
    IndexCacheFreshness freshness,
  ) {
    _repoStatus['$ecosystem\u0000$repoKey'] = freshness;
  }

  IndexCacheFreshness? repoStatus(String ecosystem, String repoKey) =>
      _repoStatus['$ecosystem\u0000$repoKey'];

  void clearRepoStatus(String ecosystem, String repoKey) {
    _repoStatus.remove('$ecosystem\u0000$repoKey');
  }

  /// Drops one stored index (manual eviction / corrupt-body
  /// recovery). Ownership and installed extensions are untouched.
  Future<void> evict(String ecosystem, Uri url) async {
    if (!isOpen) return;
    await _box.delete(_entryKey(ecosystem, url));
  }

  /// Profile-transition purge: drops every stored index body
  /// and host cooldown (an adult profile's repo indexes must
  /// not be served to Kids/incognito or the next account) and
  /// invalidates in-flight fetches via the purge generation.
  /// Device-local meta (`m:` keys, deferred-update
  /// fingerprints) is not profile data and stays. Throws on
  /// failure so the purge coordinator never claims clean. An
  /// unopened box holds nothing readable in this process; the
  /// injector opens it before any manager reads it.
  Future<void> purgeAll() async {
    _purgeGeneration++;
    _repoStatus.clear();
    if (!isOpen) return;
    for (final key in _box.keys.toList()) {
      if (key is String && (key.startsWith('i:') || key.startsWith('cd:'))) {
        await _box.delete(key);
      }
    }
  }

  /// Small device-local metadata beside the cache (deferred
  /// DEX-update fingerprints). Keys are hashed like entry keys;
  /// values must never contain a URL or token.
  Map<String, dynamic>? getMeta(String name) {
    if (!isOpen) return null;
    final raw = _box.get(_metaKey(name));
    if (raw is! Map) return null;
    return Map<String, dynamic>.from(raw);
  }

  Future<void> putMeta(String name, Map<String, dynamic> value) async {
    if (!isOpen) return;
    await _box.put(_metaKey(name), value);
  }

  Future<void> deleteMeta(String name) async {
    if (!isOpen) return;
    await _box.delete(_metaKey(name));
  }

  /// Returns the index body for [url], fetching only when the
  /// stored copy is stale (or [force] is set).
  ///
  /// [validate] is the caller's real parser: it returns false or
  /// throws for a body that must not replace the stored one.
  /// [fetcher] overrides the instance transport for this call
  /// (ecosystems with their own bounded fetch keep it).
  Future<IndexCacheResult> getOrFetch({
    required String ecosystem,
    required Uri url,
    required Duration ttl,
    bool force = false,
    bool Function(List<int> bytes)? validate,
    IndexFetcher? fetcher,
    int? maxBodyBytes,
  }) {
    final key = _entryKey(ecosystem, url);
    final generation = _purgeGeneration;
    final now = _clock.now();
    final entry = _read(key);
    if (entry != null && !force && _isFresh(entry, ttl, now)) {
      return Future.value(
        IndexCacheResult(
          bytes: entry.bytes!,
          freshness: IndexCacheFreshness.fresh,
          fetchedAt: DateTime.fromMillisecondsSinceEpoch(entry.fetchedAtMs),
        ),
      );
    }
    return _flights.run(
      '$key#$generation',
      () => _fetchAndStore(
        key: key,
        url: url,
        ttl: ttl,
        force: force,
        validate: validate,
        fetcher: fetcher ??
            _fetcher ??
            // JUNI-SEC2: even the fallback transport never
            // follows a redirect into a private host.
            dioIndexFetcher(blockPrivateRedirects: true),
        cap: maxBodyBytes ?? this.maxBodyBytes,
        generation: generation,
      ),
    );
  }

  Future<IndexCacheResult> _fetchAndStore({
    required String key,
    required Uri url,
    required Duration ttl,
    required bool force,
    required bool Function(List<int> bytes)? validate,
    required IndexFetcher fetcher,
    required int cap,
    required int generation,
  }) async {
    // A purge landed while this fetch was queued: nothing
    // stored may be served or revalidated under the new
    // profile context.
    _throwIfPurged(generation);
    var entry = _read(key);
    var now = _clock.now();
    if (entry != null && !force && _isFresh(entry, ttl, now)) {
      return IndexCacheResult(
        bytes: entry.bytes!,
        freshness: IndexCacheFreshness.fresh,
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(entry.fetchedAtMs),
      );
    }
    if (hostCooldownUntil(url.host) != null) {
      if (entry != null && entry.hasBody) {
        return _stale(entry, errorStatus: 429);
      }
      throw const IndexCacheException(
        'The host is rate-limiting requests. Try again later.',
        status: 429,
      );
    }
    if (!force && entry != null && _negativeFresh(entry, now)) {
      if (entry.hasBody) return _stale(entry);
      throw const IndexCacheException(
        'The index could not be fetched recently.',
      );
    }

    final headers = <String, String>{
      if (entry != null && entry.hasBody && entry.etag != null)
        'If-None-Match': entry.etag!,
      if (entry != null && entry.hasBody && entry.lastModified != null)
        'If-Modified-Since': entry.lastModified!,
    };

    IndexFetchResponse response;
    try {
      response = await _gated(url.host, () => fetcher(url, headers));
    } catch (e) {
      await _recordFailure(key, entry, generation: generation);
      _throwIfPurged(generation);
      if (entry != null && entry.hasBody) return _stale(entry);
      rethrow;
    }
    _throwIfPurged(generation);

    if (response.status == 304) {
      if (entry != null && entry.hasBody) {
        now = _clock.now();
        final updated = _Entry(
          bytes: entry.bytes,
          etag: response.header('etag') ?? entry.etag,
          lastModified:
              response.header('last-modified') ?? entry.lastModified,
          fetchedAtMs: now.millisecondsSinceEpoch,
        );
        await _write(key, updated, generation: generation);
        return IndexCacheResult(
          bytes: entry.bytes!,
          freshness: IndexCacheFreshness.revalidated,
          fetchedAt: now,
        );
      }
      // A 304 with nothing stored proves nothing: one
      // unconditional retry, never an empty "success".
      try {
        response = await _gated(url.host, () => fetcher(url, const {}));
      } catch (e) {
        await _recordFailure(key, entry, generation: generation);
        rethrow;
      }
      if (response.status == 304) {
        await _recordFailure(key, entry, generation: generation);
        throw const IndexCacheException(
          'The host answered 304 with no cached index.',
          status: 304,
        );
      }
      entry = null;
    }

    if (response.status == 429) {
      await recordHostRateLimited(
        url.host,
        retryAfter: parseRetryAfter(response.header('retry-after')),
      );
      await _recordFailure(key, entry, generation: generation);
      if (entry != null && entry.hasBody) {
        return _stale(entry, errorStatus: 429);
      }
      throw const IndexCacheException(
        'The host is rate-limiting requests. Try again later.',
        status: 429,
      );
    }

    if (response.status < 200 || response.status >= 300) {
      await _recordFailure(key, entry, generation: generation);
      if (entry != null && entry.hasBody) {
        return _stale(entry, errorStatus: response.status);
      }
      throw IndexCacheException(
        'The host answered HTTP ${response.status}.',
        status: response.status,
      );
    }

    if (response.bytes.length > cap || response.bytes.isEmpty) {
      await _recordFailure(key, entry, generation: generation);
      if (entry != null && entry.hasBody) return _stale(entry);
      throw IndexCacheException(
        response.bytes.isEmpty
            ? 'The index response was empty.'
            : 'The index response was too large.',
        status: response.status,
      );
    }

    if (validate != null) {
      var accepted = false;
      Object? validationError;
      try {
        accepted = validate(response.bytes);
      } catch (e) {
        validationError = e;
      }
      if (!accepted) {
        await _recordFailure(key, entry, generation: generation);
        if (entry != null && entry.hasBody) return _stale(entry);
        if (validationError != null) throw validationError;
        throw const IndexCacheException('The index was not usable.');
      }
    }

    now = _clock.now();
    final redirected =
        response.finalUrl != null && response.finalUrl != url;
    final stored = _Entry(
      bytes: response.bytes,
      etag: redirected ? null : response.header('etag'),
      lastModified: redirected ? null : response.header('last-modified'),
      fetchedAtMs: now.millisecondsSinceEpoch,
    );
    _throwIfPurged(generation);
    await _write(key, stored, generation: generation);
    return IndexCacheResult(
      bytes: response.bytes,
      freshness: IndexCacheFreshness.fetched,
      fetchedAt: now,
    );
  }

  IndexCacheResult _stale(_Entry entry, {int? errorStatus}) =>
      IndexCacheResult(
        bytes: entry.bytes!,
        freshness: IndexCacheFreshness.stale,
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(entry.fetchedAtMs),
        errorStatus: errorStatus,
      );

  Future<void> _recordFailure(
    String key,
    _Entry? entry, {
    int? generation,
  }) async {
    final nowMs = _clock.now().millisecondsSinceEpoch;
    await _write(
      key,
      _Entry(
        bytes: entry?.bytes,
        etag: entry?.etag,
        lastModified: entry?.lastModified,
        fetchedAtMs: entry?.fetchedAtMs ?? 0,
        failedAtMs: nowMs,
      ),
      generation: generation,
    );
  }

  /// After a purge, an in-flight fetch may neither serve the
  /// previous profile's stale body nor store/serve its own
  /// result under the new profile.
  void _throwIfPurged(int generation) {
    if (generation != _purgeGeneration) {
      throw const IndexCacheException(
        'The profile changed while the index was loading.',
      );
    }
  }

  /// Global concurrency cap + strict per-host serialisation.
  /// The host queue is taken first so a host's second fetch
  /// never occupies a global slot while it waits.
  Future<T> _gated<T>(String host, Future<T> Function() task) {
    final queue = _hostQueues.putIfAbsent(host.toLowerCase(), SerialQueue.new);
    return queue.run(() async {
      await _acquire();
      try {
        return await task();
      } finally {
        _release();
      }
    });
  }

  Future<void> _acquire() {
    if (_running < maxConcurrent) {
      _running++;
      return Future<void>.value();
    }
    final waiter = Completer<void>();
    _waiters.add(waiter);
    return waiter.future;
  }

  void _release() {
    if (_waiters.isNotEmpty) {
      // Hand the slot straight to the next waiter; _running
      // stays the same, so the cap is never exceeded.
      _waiters.removeAt(0).complete();
    } else {
      _running--;
    }
  }
}

/// The default Dio transport for index fetches: streamed body
/// capped at [maxBytes] (abandoned mid-read past the cap),
/// redirects followed by hand (at most [maxRedirects]) so the
/// conditional headers only ever go to the exact URL they were
/// stored for, and statuses inspected instead of thrown.
///
/// With [publicHttpsOnly] every hop must stay inside the
/// ronde-48 public-https boundary (the Nuvio/SeAnime/Stremio
/// discipline); without it the caller's existing semantics are
/// preserved (a user-added repo may legitimately be http or on
/// the LAN). [extra] marks the request for shared-client
/// interceptors, exactly as the bounded fetchers already do.
///
/// JUNI-SEC2: [blockPrivateHosts] is the legacy-ecosystem
/// boundary (Mangayomi/LNReader/DEX/provider repos): the
/// initial URL and every redirect hop must be a public
/// http/https host, so a repo or its redirect can never make
/// the app read a private/loopback/link-local response.
/// [blockPrivateRedirects] is the Stremio boundary: the
/// user-configured addon may legitimately live on the LAN,
/// but a redirect hop to a DIFFERENT private host is refused
/// before its body is read (same-host hops keep working).
IndexFetcher dioIndexFetcher({
  Dio? dio,
  int maxBytes = IndexCache.defaultMaxBodyBytes,
  Duration timeout = const Duration(seconds: 20),
  bool publicHttpsOnly = false,
  bool blockPrivateHosts = false,
  bool blockPrivateRedirects = false,
  Map<String, Object?>? extra,
  int maxRedirects = 3,
  Clock clock = const SystemClock(),
}) {
  final client = dio ?? NetworkClientProfile.suggestedRepoHealth.create();
  return (url, headers) async {
    var uri = url;
    final deadline = clock.now().add(timeout);
    for (var hop = 0; ; hop++) {
      if (publicHttpsOnly && !isPublicHttpsUrl(uri)) {
        throw const IndexCacheException(
          'Only public https URLs can be fetched.',
        );
      }
      if (blockPrivateHosts && !isPublicHttpUrl(uri)) {
        throw const IndexCacheException(
          'Only public http/https URLs can be fetched.',
        );
      }
      if (blockPrivateRedirects &&
          hop > 0 &&
          uri.host.toLowerCase() != url.host.toLowerCase() &&
          !isPublicHost(uri.host)) {
        throw const IndexCacheException(
          'Redirect to a private host was refused.',
        );
      }
      if ((blockPrivateHosts || blockPrivateRedirects) &&
          hop > 0 &&
          uri.scheme != 'http' &&
          uri.scheme != 'https') {
        throw const IndexCacheException(
          'Redirect to a non-http URL was refused.',
        );
      }
      final remaining = deadline.difference(clock.now());
      if (remaining <= Duration.zero) {
        throw const IndexCacheException('The request timed out.');
      }
      final cancel = CancelToken();
      final Response<ResponseBody> response;
      try {
        response = await client
            .get<ResponseBody>(
              uri.toString(),
              cancelToken: cancel,
              options: Options(
                responseType: ResponseType.stream,
                followRedirects: false,
                validateStatus: (_) => true,
                receiveTimeout: remaining,
                sendTimeout: remaining,
                headers: hop == 0 && headers.isNotEmpty ? headers : null,
                extra: extra,
              ),
            )
            .timeout(
              remaining,
              onTimeout: () {
                cancel.cancel();
                throw const IndexCacheException('The request timed out.');
              },
            );
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) {
          throw const IndexCacheException('The request timed out.');
        }
        // Never rethrow the DioException: its toString carries
        // the request URI, and a configured repo URL can carry
        // a token (ronde 55 fix). Status only, no URL.
        throw IndexCacheException(
          'The request failed.',
          status: e.response?.statusCode,
        );
      }
      final status = response.statusCode ?? 0;
      final responseHeaders = <String, String>{
        for (final e in response.headers.map.entries)
          e.key.toLowerCase(): e.value.join(', '),
      };
      if (status >= 300 && status < 400 && status != 304) {
        final location = response.headers.value('location');
        cancel.cancel();
        await cancelStream(response.data?.stream);
        if (location == null || location.isEmpty || hop >= maxRedirects) {
          return IndexFetchResponse(
            status: status,
            bytes: const [],
            headers: responseHeaders,
            finalUrl: uri,
          );
        }
        uri = uri.resolve(location);
        continue;
      }
      if (status != 200) {
        // Error/304 bodies prove nothing and are never read.
        cancel.cancel();
        await cancelStream(response.data?.stream);
        return IndexFetchResponse(
          status: status,
          bytes: const [],
          headers: responseHeaders,
          finalUrl: uri,
        );
      }
      final body = response.data;
      if (body == null) {
        return IndexFetchResponse(
          status: status,
          bytes: const [],
          headers: responseHeaders,
          finalUrl: uri,
        );
      }
      try {
        final bytes = await readStreamBounded(
          body.stream,
          maxBytes: maxBytes,
          deadline: deadline,
          onAbandon: cancel.cancel,
        );
        return IndexFetchResponse(
          status: status,
          bytes: bytes,
          headers: responseHeaders,
          finalUrl: uri,
        );
      } on BoundedStreamException catch (e) {
        throw IndexCacheException(
          e.failure == BoundedStreamFailure.tooLarge
              ? 'The index response was too large.'
              : 'The request timed out.',
        );
      }
    }
  };
}
