import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import '../metadata/tmdb.dart';
import '../time/clock.dart';

/// Returns the cache scope for the current identity/profile, or
/// null when the gate is closed (identity not loaded yet, Kids
/// profile, incognito). Null means the cache does not read, does
/// not write, and does not serve anything: the request proceeds
/// exactly as it would without this interceptor.
typedef CatalogCacheScope = String? Function();

/// Bounded HTTP cache for public catalogue/metadata GETs (audit
/// skills B2 sisa).
///
/// Audit before writing: the extension-index cache (`IndexCache`,
/// TTL/ETag/stale-on-error) is complete, and Jikan/Kitsu carry
/// their own memory cache, but catalogue GETs on the shared Dio
/// (TMDB rows/detail/credits/people/discover) had no HTTP cache
/// at all — only ad-hoc per-service memory caches and the Home
/// row cache. Every cold start re-fetched the same public
/// metadata, and offline those surfaces simply failed.
///
/// Deliberately narrow, fail-closed at every seam:
///
/// * Only `GET` over https to the TMDB catalogue hosts, only
///   allowlisted public path prefixes (`/3/movie/`, `/3/tv/`,
///   `/3/person/`, `/3/trending/`, `/3/discover/`, ...). Search
///   endpoints and any `query` parameter are excluded: a cached
///   search response would be a record of what was searched.
///   AniList GraphQL (POST, token-authenticated) and tracker
///   traffic are never eligible.
/// * A request carrying `Authorization`/`Cookie`, an extension/
///   scraper extra marker, or a sensitive query parameter other
///   than the app `api_key` is ineligible. The `api_key` itself
///   is stripped before keying, so it never lands in a storage
///   key, a stored value, or a log (nothing here is logged).
/// * Keys are SHA-256 over scope + normalised host + path +
///   sorted query. The fallback host normalises to the primary,
///   so a response proven on either address serves both. The
///   stored value holds a scope HASH, never the identity, the
///   URL, or any credential.
/// * Gate: identity unloaded / Kids / incognito = scope null =
///   total bypass (incognito persists nothing, Kids never reads
///   an adult profile's entries). Entries are scoped per
///   owner+profile and [purgeScope] removes one scope; the
///   injector purges the previous scope on identity/profile/
///   incognito change.
/// * Freshness: fresh iff `0 <= age < ttl` (default 6h, shortened
///   by an origin `max-age`); `no-store`/`private` responses are
///   never stored, `no-cache`/`max-age=0` store with ttl 0
///   (revalidate first, stale only when refresh fails). A stale
///   entry revalidates with `If-None-Match` when an ETag was
///   stored; a 304 restarts freshness without a body transfer.
/// * Offline/429/5xx: a stale entry (age <= [staleMax], default
///   7 days) is served labelled via [freshnessExtra] =
///   `stale` plus its fetch time — never presented as current.
///   Other 4xx and cancellations pass through untouched.
/// * 429 sets a per-host cooldown (`Retry-After`, clamped
///   60s..1h): during cooldown no request leaves the device for
///   that host — stale is served when present, otherwise an
///   honest synthetic 429. No retry loop anywhere.
/// * Caps: one body <= [maxBodyBytes], at most [maxEntries]
///   entries and [maxTotalBytes] stored bytes, oldest evicted
///   first. The box is device-local cache, excluded from
///   backups (settings-backup drift guard).
/// * A closed/unopened box degrades to no cache, never to a
///   broken request.
class CatalogHttpCache extends Interceptor {
  CatalogHttpCache({
    required CatalogCacheScope scope,
    Clock? clock,
    String? boxName,
    this.ttl = defaultTtl,
    this.staleMax = defaultStaleMax,
    this.maxEntries = defaultMaxEntries,
    this.maxBodyBytes = defaultMaxBodyBytes,
    this.maxTotalBytes = defaultMaxTotalBytes,
  }) : _scope = scope,
       _clock = clock ?? const SystemClock(),
       _boxName = boxName ?? CatalogHttpCache.boxName;

  static const String boxName = 'catalog_http_cache';
  static const Duration defaultTtl = Duration(hours: 6);
  static const Duration defaultStaleMax = Duration(days: 7);
  static const int defaultMaxEntries = 128;
  static const int defaultMaxBodyBytes = 512 * 1024;
  static const int defaultMaxTotalBytes = 8 * 1024 * 1024;

  /// Response.extra label: `fresh`, `revalidated`, or `stale`.
  /// Absent on a plain network response.
  static const String freshnessExtra = 'hutatsu.catalogCache';

  /// Response.extra fetch time (ms since epoch) of the served
  /// body, so a caller can label how old stale data is.
  static const String fetchedAtExtra = 'hutatsu.catalogCacheFetchedAtMs';

  static const _keyExtra = 'hutatsu.catalogCacheKey';
  static const _scopeHashExtra = 'hutatsu.catalogCacheScopeHash';

  static const _bypassExtras = [
    'hutatsu.nuvioScraper',
    'hutatsu.seanimeExtension',
    'hutatsu.shosetsuExtension',
    'hutatsu.hayaseExtension',
    'hutatsu.echoExtension',
    'hutatsu.indexCache',
    'hutatsu.catalogCacheBypass',
  ];

  static const _pathPrefixes = [
    '/3/movie/',
    '/3/tv/',
    '/3/person/',
    '/3/trending/',
    '/3/discover/',
    '/3/genre/',
    '/3/collection/',
    '/3/company/',
    '/3/network/',
    '/3/keyword/',
    '/3/credit/',
    '/3/certification/',
    '/3/watch/providers/',
    '/3/find/',
    '/3/configuration',
  ];

  /// Query parameters that make a request ineligible outright.
  /// `api_key` is the one exception: it is the app key the auth
  /// interceptor attaches, stripped before keying (see class doc).
  static const _sensitiveParams = {
    'token',
    'access_token',
    'session_id',
    'password',
    'secret',
    'authorization',
    'apikey',
    'api-key',
  };

  final CatalogCacheScope _scope;
  final Clock _clock;
  final String _boxName;
  final Duration ttl;
  final Duration staleMax;
  final int maxEntries;
  final int maxBodyBytes;
  final int maxTotalBytes;

  final Map<String, DateTime> _cooldownUntil = {};

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<dynamic>(boxName);
    }
  }

  bool get isOpen => Hive.isBoxOpen(_boxName);

  /// Whitelist adapter: a box already open as dynamic,
  /// Object? or Object stays readable/writable; a
  /// foreign-typed or closed box is fail-closed (null
  /// here) instead of the plain dynamic lookup throwing
  /// into read/write/purge. A foreign box is never
  /// touched, reopened or quarantined.
  _CatalogBox? get _boxOrNull {
    if (!Hive.isBoxOpen(_boxName)) return null;
    for (final open in <_CatalogBox Function()>[
      () => _CatalogBox.of(Hive.box<dynamic>(_boxName)),
      () => _CatalogBox.of(Hive.box<Object?>(_boxName)),
      () => _CatalogBox.of(Hive.box<Object>(_boxName)),
    ]) {
      try {
        return open();
      } catch (_) {}
    }
    return null;
  }

  /// Storage key for [uri] under [scope], or null when the URI
  /// is not an eligible public catalogue address. The app
  /// `api_key` is stripped; any other sensitive parameter, a
  /// search path, or a `query` parameter disqualifies the URI.
  static String? keyFor(String scope, Uri uri) {
    if (uri.scheme != 'https') return null;
    final host = uri.host.toLowerCase();
    if (host != Tmdb.host.toString() &&
        host != Tmdb.fallbackHost.toString()) {
      return null;
    }
    if (!_pathPrefixes.any(uri.path.startsWith)) return null;
    final params = <String, List<String>>{};
    for (final e in uri.queryParametersAll.entries) {
      final name = e.key.toLowerCase();
      if (name == 'api_key') continue;
      if (name == 'query' || _sensitiveParams.contains(name)) return null;
      params[e.key] = e.value;
    }
    final names = params.keys.toList()..sort();
    final query = [
      for (final name in names)
        for (final value in params[name]!)
          '${Uri.encodeQueryComponent(name)}='
              '${Uri.encodeQueryComponent(value)}',
    ].join('&');
    final material =
        '$scope\n${Tmdb.host}\n${uri.path}\n$query';
    return sha256.convert(utf8.encode(material)).toString();
  }

  static String scopeHash(String scope) =>
      sha256.convert(utf8.encode(scope)).toString();

  String? _currentScope() {
    try {
      final scope = _scope();
      return (scope == null || scope.isEmpty) ? null : scope;
    } catch (_) {
      return null; // A broken gate read fails closed.
    }
  }

  bool _eligible(RequestOptions options) {
    if (options.method.toUpperCase() != 'GET') return false;
    if (options.responseType != ResponseType.json) return false;
    for (final name in options.headers.keys) {
      final lower = name.toLowerCase();
      if (lower == 'authorization' || lower == 'cookie') return false;
    }
    for (final marker in _bypassExtras) {
      if (options.extra[marker] == true) return false;
    }
    return true;
  }

  _Entry? _read(String key) {
    final box = _boxOrNull;
    if (box == null) return null;
    final raw = box.get(key);
    if (raw == null) return null;
    final entry = _Entry.tryParse(raw);
    if (entry == null) {
      unawaited(box.delete(key).catchError((_) {}));
      return null;
    }
    if (_clock.now().millisecondsSinceEpoch - entry.fetchedAtMs >
        staleMax.inMilliseconds) {
      unawaited(box.delete(key).catchError((_) {}));
      return null;
    }
    return entry;
  }

  Response<dynamic> _serve(
    RequestOptions options,
    _Entry entry,
    String freshness,
  ) {
    return Response<dynamic>(
      requestOptions: options,
      data: jsonDecode(entry.body),
      statusCode: 200,
      statusMessage: 'OK (catalogue cache: $freshness)',
      headers: Headers.fromMap({
        'x-hutatsu-cache': [freshness],
      }),
      extra: {
        ...options.extra,
        freshnessExtra: freshness,
        fetchedAtExtra: entry.fetchedAtMs,
      },
    );
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final scope = _currentScope();
    if (scope == null || !_eligible(options)) {
      handler.next(options);
      return;
    }
    final key = keyFor(scope, options.uri);
    if (key == null) {
      handler.next(options);
      return;
    }
    options.extra[_keyExtra] = key;
    options.extra[_scopeHashExtra] = scopeHash(scope);
    final entry = _read(key);
    final now = _clock.now();
    if (entry != null && entry.isFresh(now)) {
      handler.resolve(_serve(options, entry, 'fresh'));
      return;
    }
    final cooldown = _cooldownUntil[Tmdb.host.toString()];
    if (cooldown != null && now.isBefore(cooldown)) {
      if (entry != null) {
        handler.resolve(_serve(options, entry, 'stale'));
      } else {
        handler.reject(
          DioException(
            requestOptions: options,
            response: Response<dynamic>(
              requestOptions: options,
              statusCode: 429,
              statusMessage: 'Catalogue rate-limit cooldown',
              extra: {freshnessExtra: 'cooldown'},
            ),
            type: DioExceptionType.badResponse,
            message: 'Catalogue rate-limit cooldown',
          ),
        );
      }
      return;
    }
    if (entry?.etag != null &&
        !options.headers.keys.any(
          (n) => n.toLowerCase() == 'if-none-match',
        )) {
      options.headers['If-None-Match'] = entry!.etag;
    }
    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final options = response.requestOptions;
    if (response.statusCode == 304) {
      final served = await _revalidated(options);
      if (served != null) {
        handler.resolve(served);
        return;
      }
    } else if (response.statusCode == 200) {
      await _store(response);
    }
    handler.next(response);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final status = err.response?.statusCode;
    if (status == 429 && options.extra[_keyExtra] is String) {
      _startCooldown(err.response?.headers.value('retry-after'));
    }
    if (status == 304) {
      final served = await _revalidated(options);
      if (served != null) {
        handler.resolve(served);
        return;
      }
      handler.next(err);
      return;
    }
    final staleWorthy =
        err.type != DioExceptionType.cancel &&
        (status == null || status == 429 || status >= 500);
    if (staleWorthy) {
      final entry = _entryFor(options);
      if (entry != null) {
        handler.resolve(_serve(options, entry, 'stale'));
        return;
      }
    }
    handler.next(err);
  }

  /// The entry captured at request time, re-checked against the
  /// live gate: if identity/profile/incognito changed while the
  /// request was in flight, nothing is served or stored.
  _Entry? _entryFor(RequestOptions options) {
    final key = options.extra[_keyExtra];
    final captured = options.extra[_scopeHashExtra];
    if (key is! String || captured is! String) return null;
    final scope = _currentScope();
    if (scope == null || scopeHash(scope) != captured) return null;
    final entry = _read(key);
    if (entry == null || entry.scopeHash != captured) return null;
    return entry;
  }

  Future<Response<dynamic>?> _revalidated(RequestOptions options) async {
    final entry = _entryFor(options);
    if (entry == null) return null;
    final refreshed = entry.copyWith(
      fetchedAtMs: _clock.now().millisecondsSinceEpoch,
    );
    try {
      await _boxOrNull?.put(options.extra[_keyExtra] as String, refreshed.toMap());
    } catch (_) {
      // Serving the proven body matters more than persisting
      // the refreshed timestamp.
    }
    return _serve(options, refreshed, 'revalidated');
  }

  Future<void> _store(Response<dynamic> response) async {
    // A response this cache itself served (fresh/revalidated/
    // stale) re-enters the response chain; storing it again
    // would restart its TTL on every hit and it would never
    // expire. Only plain network responses are stored.
    if (response.extra[freshnessExtra] != null) return;
    final options = response.requestOptions;
    final key = options.extra[_keyExtra];
    final captured = options.extra[_scopeHashExtra];
    if (key is! String || captured is! String || !isOpen) return;
    final scope = _currentScope();
    if (scope == null || scopeHash(scope) != captured) return;
    final data = response.data;
    if (data is! Map && data is! List) return;
    final cacheControl =
        response.headers.value('cache-control')?.toLowerCase() ?? '';
    final directives = cacheControl.split(',').map((d) => d.trim()).toSet();
    if (directives.contains('no-store') || directives.contains('private')) {
      return;
    }
    var effectiveTtl = ttl;
    if (directives.contains('no-cache')) effectiveTtl = Duration.zero;
    for (final directive in directives) {
      if (directive.startsWith('max-age=')) {
        final seconds = int.tryParse(directive.substring(8));
        if (seconds != null && seconds >= 0) {
          final origin = Duration(seconds: seconds);
          if (origin < effectiveTtl) effectiveTtl = origin;
        }
      }
    }
    final String body;
    try {
      body = jsonEncode(data);
    } catch (_) {
      return;
    }
    if (utf8.encode(body).length > maxBodyBytes) return;
    final entry = _Entry(
      scopeHash: captured,
      fetchedAtMs: _clock.now().millisecondsSinceEpoch,
      ttlSeconds: effectiveTtl.inSeconds,
      body: body,
      etag: response.headers.value('etag'),
    );
    try {
      await _boxOrNull?.put(key, entry.toMap());
      await _evict(keep: key);
    } catch (_) {
      // Cache writes never break a successful response.
    }
  }

  Future<void> _evict({required String keep}) async {
    final box = _boxOrNull;
    if (box == null) return;
    final rows = <({String key, int fetchedAtMs, int bytes})>[];
    var total = 0;
    for (final key in box.keys) {
      if (key is! String) continue;
      final entry = _Entry.tryParse(box.get(key));
      if (entry == null) {
        await box.delete(key);
        continue;
      }
      final bytes = utf8.encode(entry.body).length;
      total += bytes;
      rows.add((key: key, fetchedAtMs: entry.fetchedAtMs, bytes: bytes));
    }
    rows.sort((a, b) => a.fetchedAtMs.compareTo(b.fetchedAtMs));
    var count = rows.length;
    for (final row in rows) {
      if (count <= maxEntries && total <= maxTotalBytes) break;
      if (row.key == keep) continue;
      await box.delete(row.key);
      count--;
      total -= row.bytes;
    }
  }

  void _startCooldown(String? retryAfter) {
    var wait = const Duration(seconds: 60);
    final seconds = int.tryParse(retryAfter?.trim() ?? '');
    if (seconds != null) wait = Duration(seconds: seconds);
    if (wait < const Duration(seconds: 60)) {
      wait = const Duration(seconds: 60);
    }
    if (wait > const Duration(hours: 1)) wait = const Duration(hours: 1);
    _cooldownUntil[Tmdb.host.toString()] = _clock.now().add(wait);
  }

  /// Removes every entry belonging to [scope] (profile switch,
  /// identity change, incognito on). Other scopes are untouched.
  Future<void> purgeScope(String scope) async {
    final box = _boxOrNull;
    if (box == null) return;
    final hash = scopeHash(scope);
    for (final key in box.keys.toList()) {
      final entry = _Entry.tryParse(box.get(key));
      if (entry != null && entry.scopeHash == hash) {
        await box.delete(key);
      }
    }
  }

  Future<void> purgeAll() async {
    await _boxOrNull?.clear();
  }
}

class _Entry {
  const _Entry({
    required this.scopeHash,
    required this.fetchedAtMs,
    required this.ttlSeconds,
    required this.body,
    this.etag,
  });

  final String scopeHash;
  final int fetchedAtMs;
  final int ttlSeconds;
  final String body;
  final String? etag;

  bool isFresh(DateTime now) {
    final ageMs = now.millisecondsSinceEpoch - fetchedAtMs;
    return ageMs >= 0 && ageMs < ttlSeconds * 1000;
  }

  _Entry copyWith({int? fetchedAtMs}) => _Entry(
    scopeHash: scopeHash,
    fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
    ttlSeconds: ttlSeconds,
    body: body,
    etag: etag,
  );

  Map<String, dynamic> toMap() => {
    's': scopeHash,
    't': fetchedAtMs,
    'ttl': ttlSeconds,
    'b': body,
    'e': ?etag,
  };

  static _Entry? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final scopeHash = raw['s'];
    final fetchedAtMs = raw['t'];
    final ttlSeconds = raw['ttl'];
    final body = raw['b'];
    final etag = raw['e'];
    if (scopeHash is! String ||
        fetchedAtMs is! int ||
        ttlSeconds is! int ||
        body is! String ||
        (etag != null && etag is! String)) {
      return null;
    }
    try {
      jsonDecode(body);
    } catch (_) {
      return null;
    }
    return _Entry(
      scopeHash: scopeHash,
      fetchedAtMs: fetchedAtMs,
      ttlSeconds: ttlSeconds,
      body: body,
      etag: etag as String?,
    );
  }
}

class _CatalogBox {
  const _CatalogBox({
    required this.get,
    required this.put,
    required this.delete,
    required this.keys,
    required this.clear,
  });

  final Object? Function(String key) get;
  final Future<void> Function(String key, Object? value) put;
  final Future<void> Function(String key) delete;
  final Iterable<dynamic> keys;
  final Future<void> Function() clear;

  static _CatalogBox of<T>(Box<T> box) => _CatalogBox(
    get: (key) => box.get(key),
    put: (key, value) => box.put(key, value as T),
    delete: (key) => box.delete(key),
    keys: box.keys,
    clear: () async {
      await box.clear();
    },
  );
}
