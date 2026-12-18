import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';

import 'public_https_url.dart';

/// Host seam for the pure-Dart `dio_cache_interceptor` package: an
/// in-memory HTTP cache for PUBLIC catalog GETs only.
///
/// Why a separate seam instead of an interceptor on the shared
/// provider Dio: that client injects credentials (a TMDB `api_key`
/// query parameter, AniList/Simkl conventions, per-service bearer
/// tokens and cookies at call sites), so caching on it could store
/// authenticated responses and embed credential query strings in
/// cache keys. This seam owns a dedicated Dio pair that never carries
/// credentials:
///
/// - Only GET exists in the API; POST is impossible by construction
///   and `allowPostMethod` stays false.
/// - Only public HTTPS URLs (see [isPublicHttpsUrl]) with no
///   user-info, fragment, or credential query keys. A credential
///   query or a sensitive header (Authorization, Cookie, API keys,
///   ...) is refused outright, never forwarded and never cached;
///   authenticated traffic belongs on the shared client.
/// - Search/title query parameters and oversized query values are
///   fetched but never cached, so titles never enter a cache key.
/// - The gate is checked on every call: identity not loaded or NSFW
///   media without the explicit 18+ toggle blocks the fetch; Kids,
///   incognito, and NSFW-with-toggle fetches bypass the cache
///   completely (no read, no write) through a second Dio that has no
///   cache interceptor at all. Bypass deliberately avoids the
///   package's `noCache` policy, whose response phase deletes any
///   previous entry for the key.
/// - Entries are partitioned by a hash of the opaque profile scope
///   the host supplies; a scope change (or an identity-unloaded
///   call) clears the whole store before anything else happens, so
///   nothing is ever served across accounts/profiles.
/// - Cache keys are SHA-256 hex of partition + normalized URL +
///   allowlisted headers. No title, token, or raw query string is
///   ever a key, and [PublicHttpCacheResult.logSummary] carries no
///   URL, header, or body detail.
///
/// The package itself is not trusted blindly. It respects
/// `no-store` and `Vary: *`, but it would happily store `private`
/// responses, responses carrying `Set-Cookie`, 404/redirect
/// statuses, and multi-year `max-age` values, and its max-stale
/// touch can keep an entry alive indefinitely under regular hits.
/// A guarded store wrapper therefore re-validates every entry on
/// write and on read: status 200 only, no `private`/`no-store`, no
/// `Set-Cookie`, `Vary` limited to headers already in the key,
/// JSON/XML/text content types only, bounded entry size, bounded
/// freshness lifetime, and a hard maximum entry age.
///
/// The store is the package's volatile [MemCacheStore] (LRU, bounded
/// total and per-entry size): nothing survives process death, which
/// is the honest trade-off until a persistent store package passes
/// its own license/ABI audit. HTTP directives are respected
/// ([CachePolicy.request], never a force policy), stale-on-error is
/// limited to 500/502/503/504 and network failure within the
/// max-stale window (never 401/403/404/429), and priority is capped
/// at normal.
///
/// This seam is registered lazily in DI and is not yet wired into a
/// production surface; callers keep using the shared Dio until a
/// gated catalog surface adopts it explicitly.

/// Gate snapshot supplied by the host at every call.
class PublicHttpCacheGateContext {
  const PublicHttpCacheGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
    required this.adultToggle18,
    required this.profileScope,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;

  /// Explicit 18+ toggle on an adult profile.
  final bool adultToggle18;

  /// Opaque host identifier for the active account/profile
  /// partition. Only its SHA-256 hash is kept; an empty scope is
  /// treated as identity not loaded.
  final String profileScope;
}

/// How a fetch was served.
enum PublicHttpCacheDisposition {
  /// Fetched from the network through the cache-enabled client
  /// (the response may or may not have been stored, depending on
  /// its HTTP directives and the guarded store).
  network,

  /// Served from the in-memory cache without a network fetch, or
  /// served stale after an allowed error/network failure.
  cacheHit,

  /// Fetched from the network with the cache completely bypassed
  /// (Kids, incognito, NSFW, or a non-cacheable request shape).
  bypassed,

  /// Refused before any network or cache access; see
  /// [PublicHttpCacheResult.block].
  blocked,
}

/// Why a fetch was refused. Honest reasons, never carrying URL,
/// header, or media details.
enum PublicHttpCacheBlock {
  identityNotLoaded,
  nsfwNeedsAdultToggle,
  invalidUrl,
  credentialUrl,
  sensitiveHeaders,
  unsupportedResponseType,
  disposed,
}

/// Why a fetch bypassed the cache.
enum PublicHttpCacheBypass {
  kidsProfile,
  incognito,
  nsfwMedia,
  searchQuery,
  ineligibleRequest,
  redirected,
}

/// Cache priority the host may ask for. Deliberately no `high`:
/// public catalog entries must never outrank everything else in
/// the bounded store.
enum PublicHttpCachePriority { low, normal }

/// Result of a [PublicHttpCache.get] call. Network failures throw
/// [DioException] as usual (callers must not log its request
/// options); gate/eligibility refusals return [disposition]
/// blocked with a [block] reason instead of throwing.
class PublicHttpCacheResult {
  const PublicHttpCacheResult({
    required this.disposition,
    this.statusCode,
    this.data,
    this.headers = const {},
    this.block,
    this.bypass,
    this.droppedHeaderCount = 0,
  });

  final PublicHttpCacheDisposition disposition;
  final int? statusCode;

  /// Decoded body (JSON value, String, or bytes per response type).
  final dynamic data;

  /// Allowlisted response headers only (content type, validators,
  /// freshness). `Set-Cookie` and everything else never surface.
  final Map<String, String> headers;

  final PublicHttpCacheBlock? block;
  final PublicHttpCacheBypass? bypass;

  /// Non-allowlisted, non-sensitive request headers that were
  /// dropped instead of forwarded (e.g. Referer).
  final int droppedHeaderCount;

  bool get fromCache =>
      disposition == PublicHttpCacheDisposition.cacheHit;

  /// Safe one-line summary: no URL, title, header, or body detail.
  String get logSummary =>
      'public_http_cache disposition=${disposition.name}'
      '${statusCode == null ? '' : ' status=$statusCode'}'
      '${block == null ? '' : ' block=${block!.name}'}'
      '${bypass == null ? '' : ' bypass=${bypass!.name}'}';
}

class PublicHttpCache {
  PublicHttpCache({
    HttpClientAdapter? adapter,
    int maxSizeBytes = _defaultMaxSizeBytes,
    int maxEntryBytes = _defaultMaxEntryBytes,
    Duration defaultMaxStale = const Duration(days: 1),
    DateTime Function()? clock,
  }) : _maxEntryBytes = maxEntryBytes.clamp(1024, 2 * 1024 * 1024),
       _defaultMaxStale = _clampMaxStale(defaultMaxStale),
       _clock = clock ?? DateTime.now {
    final maxSize = maxSizeBytes.clamp(64 * 1024, 32 * 1024 * 1024);
    _store = _GuardedMemStore(
      maxSizeBytes: maxSize < _maxEntryBytes ? _maxEntryBytes : maxSize,
      maxEntryBytes: _maxEntryBytes,
      clock: _clock,
    );
    _cachedDio = _buildDio(adapter);
    _plainDio = _buildDio(adapter);
    // Global backstop policy is noCache: only a per-request options
    // object built by get() after every gate/eligibility check may
    // enable caching. The Dio instances are private, so nothing
    // else can reach the interceptor.
    _cachedDio.interceptors.add(
      DioCacheInterceptor(
        options: CacheOptions(
          store: _store,
          policy: CachePolicy.noCache,
          allowPostMethod: false,
        ),
      ),
    );
  }

  static const int _defaultMaxSizeBytes = 8 * 1024 * 1024;
  static const int _defaultMaxEntryBytes = 512 * 1024;

  /// Hard ceiling for freshness lifetime and entry age, however
  /// generous the origin's directives are.
  static const Duration maxEntryAge = Duration(days: 7);

  late final _GuardedMemStore _store;
  late final Dio _cachedDio;
  late final Dio _plainDio;
  final int _maxEntryBytes;
  final Duration _defaultMaxStale;
  final DateTime Function() _clock;

  String? _activePartition;
  bool _disposed = false;

  static Duration _clampMaxStale(Duration value) {
    if (value.isNegative) return Duration.zero;
    if (value > maxEntryAge) return maxEntryAge;
    return value;
  }

  Dio _buildDio(HttpClientAdapter? adapter) {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
        sendTimeout: const Duration(seconds: 8),
        headers: const {'User-Agent': 'Mozilla/5.0 (compatible; Hutatsu)'},
      ),
    );
    if (adapter != null) dio.httpClientAdapter = adapter;
    return dio;
  }

  /// Fetches [url] as a public catalog GET under [gate].
  ///
  /// [isNsfw] marks adult media metadata: without the 18+ toggle
  /// the fetch is blocked; with it, the fetch bypasses the cache.
  /// [headers] may only carry Accept / Accept-Language / User-Agent
  /// into the cache key; sensitive headers block the call, other
  /// headers are dropped and the fetch bypasses the cache.
  /// [maxStale] bounds how long a stale entry may be served on an
  /// allowed error (clamped to [maxEntryAge]). [forceRefresh]
  /// skips the cache read but still stores a cacheable response.
  Future<PublicHttpCacheResult> get(
    Uri url, {
    required PublicHttpCacheGateContext gate,
    bool isNsfw = false,
    Map<String, String> headers = const {},
    ResponseType responseType = ResponseType.json,
    Duration? maxStale,
    PublicHttpCachePriority priority = PublicHttpCachePriority.normal,
    bool allowStaleOnError = true,
    bool forceRefresh = false,
    CancelToken? cancelToken,
  }) async {
    if (_disposed) {
      return const PublicHttpCacheResult(
        disposition: PublicHttpCacheDisposition.blocked,
        block: PublicHttpCacheBlock.disposed,
      );
    }

    // Partition discipline first: an identity-unloaded call or a
    // profile-scope change clears every entry before anything is
    // read, written, or fetched, so a previous profile's catalog
    // never lingers into the next one.
    final scope = gate.profileScope.trim();
    if (!gate.identityLoaded || scope.isEmpty) {
      await _store.clean();
      _activePartition = null;
      return const PublicHttpCacheResult(
        disposition: PublicHttpCacheDisposition.blocked,
        block: PublicHttpCacheBlock.identityNotLoaded,
      );
    }
    final partition = _hash(scope);
    if (_activePartition != null && _activePartition != partition) {
      await _store.clean();
    }
    _activePartition = partition;

    if (isNsfw && !gate.adultToggle18) {
      return const PublicHttpCacheResult(
        disposition: PublicHttpCacheDisposition.blocked,
        block: PublicHttpCacheBlock.nsfwNeedsAdultToggle,
      );
    }
    if (responseType == ResponseType.stream) {
      return const PublicHttpCacheResult(
        disposition: PublicHttpCacheDisposition.blocked,
        block: PublicHttpCacheBlock.unsupportedResponseType,
      );
    }
    final urlCheck = _checkUrl(url);
    if (urlCheck.block != null) {
      return PublicHttpCacheResult(
        disposition: PublicHttpCacheDisposition.blocked,
        block: urlCheck.block,
      );
    }
    final headerCheck = _checkHeaders(headers);
    if (headerCheck.sensitive) {
      return const PublicHttpCacheResult(
        disposition: PublicHttpCacheDisposition.blocked,
        block: PublicHttpCacheBlock.sensitiveHeaders,
      );
    }

    final bypass = gate.isKids
        ? PublicHttpCacheBypass.kidsProfile
        : gate.isIncognito
        ? PublicHttpCacheBypass.incognito
        : isNsfw
        ? PublicHttpCacheBypass.nsfwMedia
        : urlCheck.bypass ??
              (headerCheck.dropped > 0
                  ? PublicHttpCacheBypass.ineligibleRequest
                  : null);

    if (bypass != null) {
      final response = await _plainDio.getUri<dynamic>(
        url,
        options: Options(
          headers: headerCheck.allowlisted,
          responseType: responseType,
        ),
        cancelToken: cancelToken,
      );
      return PublicHttpCacheResult(
        disposition: PublicHttpCacheDisposition.bypassed,
        statusCode: response.statusCode,
        data: response.data,
        headers: _filterResponseHeaders(response.headers),
        bypass: bypass,
        droppedHeaderCount: headerCheck.dropped,
      );
    }

    final key = _cacheKey(
      partition: partition,
      url: url,
      headers: headerCheck.allowlisted,
    );
    final options = CacheOptions(
      store: _store,
      policy: forceRefresh ? CachePolicy.refresh : CachePolicy.request,
      // Stale-on-error only for transient origin failures, never
      // for auth/not-found/rate-limit answers.
      hitCacheOnErrorCodes: allowStaleOnError
          ? const [500, 502, 503, 504]
          : const [],
      hitCacheOnNetworkFailure: allowStaleOnError,
      maxStale: _clampMaxStale(maxStale ?? _defaultMaxStale),
      priority: priority == PublicHttpCachePriority.low
          ? CachePriority.low
          : CachePriority.normal,
      allowPostMethod: false,
      // The key is fully determined by the gate-checked request;
      // the package's url/headers/body inputs are ignored so a
      // conditional header injected during revalidation can never
      // change the key.
      keyBuilder: ({required url, headers, body}) => key,
    );
    final response = await _cachedDio.getUri<dynamic>(
      url,
      options: Options(
        headers: headerCheck.allowlisted,
        responseType: responseType,
        extra: options.toExtra(),
      ),
      cancelToken: cancelToken,
    );

    // A redirect means the body came from a different URL than the
    // one that was gate-checked and keyed. Never keep it cached
    // under the original key (cross-host or credential redirect
    // poisoning); the caller still gets the body it asked for.
    if (response.realUri != url) {
      await _store.delete(key);
      return PublicHttpCacheResult(
        disposition: PublicHttpCacheDisposition.bypassed,
        statusCode: response.statusCode,
        data: response.data,
        headers: _filterResponseHeaders(response.headers),
        bypass: PublicHttpCacheBypass.redirected,
      );
    }

    final fromNetwork = response.extra[extraFromNetworkKey];
    return PublicHttpCacheResult(
      disposition: fromNetwork == false
          ? PublicHttpCacheDisposition.cacheHit
          : PublicHttpCacheDisposition.network,
      statusCode: response.statusCode,
      data: response.data,
      headers: _filterResponseHeaders(response.headers),
    );
  }

  /// Drops every cached entry (logout, profile switch, manual
  /// refresh). Safe to call repeatedly.
  Future<void> clear() async {
    await _store.clean();
    _activePartition = null;
  }

  /// Releases both clients and the store. Idempotent; later calls
  /// return a blocked result instead of touching the network.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _cachedDio.close(force: true);
    _plainDio.close(force: true);
    await _store.close();
  }

  /// The cache key [get] would use, exposed so tests can prove key
  /// separation (partition, query, language) and that no raw title
  /// or token ever appears in a key.
  static String debugCacheKey({
    required String profileScope,
    required Uri url,
    Map<String, String> headers = const {},
  }) {
    return _cacheKey(
      partition: _hash(profileScope.trim()),
      url: url,
      headers: _checkHeaders(headers).allowlisted,
    );
  }

  static String _hash(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  static String _cacheKey({
    required String partition,
    required Uri url,
    required Map<String, String> headers,
  }) {
    final query = url.queryParametersAll.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final normalizedQuery = query
        .map(
          (e) =>
              '${Uri.encodeQueryComponent(e.key)}='
              '${(e.value.toList()..sort()).map(Uri.encodeQueryComponent).join(',')}',
        )
        .join('&');
    final normalizedHeaders = (headers.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key)))
        .map((e) => '${e.key}:${e.value.trim()}')
        .join('\n');
    return _hash(
      'hutatsu-public-http-cache-v1\n$partition\nGET\n'
      '${url.scheme.toLowerCase()}://${url.host.toLowerCase()}'
      '${url.hasPort ? ':${url.port}' : ''}${url.path}'
      '${normalizedQuery.isEmpty ? '' : '?$normalizedQuery'}\n'
      '$normalizedHeaders',
    );
  }

  static ({PublicHttpCacheBlock? block, PublicHttpCacheBypass? bypass})
  _checkUrl(Uri url) {
    if (!isPublicHttpsUrl(url) ||
        url.hasFragment ||
        url.toString().length > 2048) {
      return (block: PublicHttpCacheBlock.invalidUrl, bypass: null);
    }
    for (final segment in url.pathSegments) {
      if (segment.length > 128 || _looksLikeToken(segment)) {
        return (block: null, bypass: PublicHttpCacheBypass.ineligibleRequest);
      }
    }
    final params = url.queryParametersAll;
    if (params.length > 16) {
      return (block: null, bypass: PublicHttpCacheBypass.ineligibleRequest);
    }
    for (final entry in params.entries) {
      final key = entry.key.toLowerCase();
      if (_isCredentialQueryKey(key)) {
        return (block: PublicHttpCacheBlock.credentialUrl, bypass: null);
      }
      if (_searchQueryKeys.contains(key)) {
        return (block: null, bypass: PublicHttpCacheBypass.searchQuery);
      }
      if (!RegExp(r'^[A-Za-z0-9_.\-]{1,64}$').hasMatch(entry.key)) {
        return (block: null, bypass: PublicHttpCacheBypass.ineligibleRequest);
      }
      for (final value in entry.value) {
        if (value.length > 128 ||
            _hasControl(value) ||
            _looksLikeToken(value)) {
          return (block: null, bypass: PublicHttpCacheBypass.ineligibleRequest);
        }
      }
    }
    return (block: null, bypass: null);
  }

  static const Set<String> _searchQueryKeys = {
    'q',
    'query',
    'search',
    'keyword',
    'keywords',
    'title',
  };

  static bool _isCredentialQueryKey(String key) {
    const exact = {
      'api_key',
      'apikey',
      'access_token',
      'refresh_token',
      'id_token',
      'auth_token',
      'token',
      'secret',
      'client_secret',
      'password',
      'passwd',
      'authorization',
      'auth',
      'cookie',
      'session',
      'session_id',
      'credential',
      'credentials',
      'signature',
      'sig',
      'code',
      'otp',
      'csrf',
      'xsrf',
      'private_key',
      'access_key',
      'x-amz-signature',
      'x-amz-credential',
      'x-amz-security-token',
      'x-goog-signature',
      'x-goog-credential',
    };
    if (exact.contains(key)) return true;
    return key.contains('token') ||
        key.contains('secret') ||
        key.contains('password') ||
        key.contains('credential') ||
        key.contains('signature') ||
        key.contains('api_key') ||
        key.contains('apikey') ||
        key.startsWith('x-amz-') ||
        key.startsWith('x-goog-');
  }

  static bool _looksLikeToken(String value) {
    // JWT shape: three base64url segments, long enough to matter.
    return value.length > 30 &&
        RegExp(
          r'^[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+$',
        ).hasMatch(value);
  }

  static bool _hasControl(String value) =>
      value.codeUnits.any((c) => c < 0x20 || c == 0x7f);

  static ({
    Map<String, String> allowlisted,
    bool sensitive,
    int dropped,
  })
  _checkHeaders(Map<String, String> headers) {
    const allowlist = {'accept', 'accept-language', 'user-agent'};
    final allowlisted = <String, String>{};
    var sensitive = false;
    var dropped = 0;
    for (final entry in headers.entries) {
      final name = entry.key.toLowerCase().trim();
      final value = entry.value;
      if (_isSensitiveHeader(name)) {
        sensitive = true;
        continue;
      }
      if (!allowlist.contains(name) ||
          value.length > 256 ||
          _hasControl(value)) {
        dropped++;
        continue;
      }
      allowlisted[name] = value.trim();
    }
    return (allowlisted: allowlisted, sensitive: sensitive, dropped: dropped);
  }

  static bool _isSensitiveHeader(String name) {
    const exact = {
      'authorization',
      'proxy-authorization',
      'cookie',
      'set-cookie',
      'x-api-key',
      'api-key',
      'x-auth-token',
      'x-access-token',
      'x-session-id',
      'x-csrf-token',
      'x-xsrf-token',
    };
    return exact.contains(name) ||
        name.contains('token') ||
        name.contains('secret') ||
        name.contains('password') ||
        name.contains('credential') ||
        name.contains('auth');
  }

  static Map<String, String> _filterResponseHeaders(Headers headers) {
    const allowlist = {
      'content-type',
      'etag',
      'cache-control',
      'expires',
      'last-modified',
      'date',
      'age',
      'vary',
    };
    final result = <String, String>{};
    headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (allowlist.contains(lower)) result[lower] = values.join(',');
    });
    return result;
  }
}

/// [MemCacheStore] behind host validation. The package decides
/// cacheability from directives; this wrapper decides whether an
/// entry may exist at all, on both write and read, so a poisoned
/// or over-generous origin response can never be stored or served.
class _GuardedMemStore extends CacheStore {
  _GuardedMemStore({
    required int maxSizeBytes,
    required this.maxEntryBytes,
    required this.clock,
  }) : _inner = MemCacheStore(
         maxSize: maxSizeBytes,
         maxEntrySize: maxEntryBytes,
       );

  final MemCacheStore _inner;
  final int maxEntryBytes;
  final DateTime Function() clock;

  static final RegExp _keyPattern = RegExp(r'^[0-9a-f]{64}$');

  bool _entryAllowed(CacheResponse entry) {
    if (!_keyPattern.hasMatch(entry.key)) return false;
    if (entry.statusCode != 200) return false;
    final content = entry.content;
    if (content == null || content.length > maxEntryBytes) return false;
    final control = entry.cacheControl;
    if (control.noStore || control.privacy == 'private') return false;
    // no-cache / must-revalidate entries must be revalidated before
    // use; the package would still serve them stale after a failed
    // revalidation (503/network), so they are not stored at all.
    if (control.noCache || control.mustRevalidate) return false;
    if (control.maxAge > PublicHttpCache.maxEntryAge.inSeconds) {
      return false;
    }
    final now = clock().toUtc();
    // Hard age ceiling: the package's max-stale touch extends an
    // entry on every hit, so without this an entry could be served
    // forever. Age is measured from when the origin answered.
    if (entry.responseDate.isBefore(now.subtract(PublicHttpCache.maxEntryAge)) ||
        entry.responseDate.isAfter(now.add(const Duration(hours: 1)))) {
      return false;
    }
    // A future Date header would make the entry look perpetually
    // young to the package's age calculation.
    final date = entry.date;
    if (date != null && date.isAfter(now.add(const Duration(hours: 1)))) {
      return false;
    }
    // Heuristic freshness (10% of Last-Modified age) must stay
    // inside the same ceiling as explicit directives.
    if (control.maxAge < 0 && entry.expires == null) {
      final lastModified = entry.lastModified;
      if (lastModified == null) {
        // No explicit freshness and no validator heuristic: only
        // an ETag entry is worth keeping for revalidation.
        if (entry.eTag == null) return false;
      } else {
        try {
          final modified = HttpDate.parse(lastModified);
          final heuristicAge = (date ?? entry.responseDate).difference(
            modified,
          );
          if (heuristicAge > PublicHttpCache.maxEntryAge * 10) return false;
        } catch (_) {
          return false;
        }
      }
    }
    final expires = entry.expires;
    if (expires != null &&
        expires.isAfter(now.add(PublicHttpCache.maxEntryAge))) {
      return false;
    }
    final maxStale = entry.maxStale;
    if (maxStale != null &&
        maxStale.isAfter(
          now.add(PublicHttpCache.maxEntryAge + const Duration(days: 1)),
        )) {
      return false;
    }
    // The stored URL must still pass the same eligibility the
    // request passed; anything else was not written by this seam.
    final url = Uri.tryParse(entry.url);
    if (url == null) return false;
    final urlCheck = PublicHttpCache._checkUrl(url);
    if (urlCheck.block != null || urlCheck.bypass != null) return false;

    final headers = entry.getHeaders();
    final lower = <String, String>{
      for (final e in headers.entries) e.key.toLowerCase(): e.value,
    };
    if (lower.containsKey('set-cookie')) return false;
    // Raw directive check as a second line behind the package
    // parser (quoted or oddly-spaced private/no-store tokens).
    final rawControl = (lower['cache-control'] ?? '').toLowerCase();
    final tokens = rawControl
        .split(',')
        .map((t) => t.trim().split('=').first.trim())
        .toSet();
    if (tokens.contains('private') || tokens.contains('no-store')) {
      return false;
    }
    // Vary may only name headers already folded into the key (plus
    // Accept-Encoding, which Dio negotiates transparently).
    final vary = lower['vary'];
    if (vary != null) {
      const allowedVary = {
        'accept',
        'accept-language',
        'user-agent',
        'accept-encoding',
      };
      for (final token in vary.split(',')) {
        if (!allowedVary.contains(token.trim().toLowerCase())) {
          return false;
        }
      }
    }
    final disposition = (lower['content-disposition'] ?? '').toLowerCase();
    if (disposition.split(';').first.trim() == 'attachment') return false;
    final contentType = (lower['content-type'] ?? '')
        .split(';')
        .first
        .trim()
        .toLowerCase();
    final typeAllowed =
        contentType == 'application/json' ||
        contentType.endsWith('+json') ||
        contentType == 'text/plain' ||
        contentType == 'application/xml' ||
        contentType == 'text/xml' ||
        contentType.endsWith('+xml');
    if (!typeAllowed) return false;
    final contentLength = int.tryParse(lower['content-length'] ?? '');
    if (contentLength != null && contentLength > maxEntryBytes) {
      return false;
    }
    return true;
  }

  @override
  Future<bool> exists(String key) async =>
      _keyPattern.hasMatch(key) && await _inner.exists(key);

  @override
  Future<CacheResponse?> get(String key) async {
    if (!_keyPattern.hasMatch(key)) return null;
    final entry = await _inner.get(key);
    if (entry == null) return null;
    if (!_entryAllowed(entry)) {
      await _inner.delete(key);
      return null;
    }
    return entry;
  }

  @override
  Future<List<CacheResponse>> getFromPath(
    RegExp pathPattern, {
    Map<String, String?>? queryParams,
  }) async => const [];

  @override
  Future<void> set(CacheResponse response) async {
    if (!_entryAllowed(response)) {
      // Refuse the write and make sure no earlier entry survives
      // under this key either.
      await _inner.delete(response.key);
      return;
    }
    await _inner.set(response);
  }

  @override
  Future<void> delete(String key, {bool staleOnly = false}) =>
      _inner.delete(key, staleOnly: staleOnly);

  @override
  Future<void> deleteFromPath(
    RegExp pathPattern, {
    Map<String, String?>? queryParams,
  }) async {}

  @override
  Future<void> clean({
    CachePriority priorityOrBelow = CachePriority.high,
    bool staleOnly = false,
  }) => _inner.clean(priorityOrBelow: priorityOrBelow, staleOnly: staleOnly);

  @override
  Future<void> close() => _inner.close();
}
