import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../logging/error_reporting.dart';

/// BE6: cache translator (memori + Upstash/KV REST) + fallback berurutan
/// translator milik owner (google-translate-api-x, deep-translator, Lingva)
/// + rate-limit fail-closed.
///
/// Aturan keras:
/// - Tidak ada endpoint publik bawaan. Provider tanpa base URL konfigurasi
///   owner = nonaktif; tidak pernah jatuh ke instance publik orang lain.
/// - Base URL wajib HTTPS (HTTP hanya localhost untuk dev).
/// - Token Upstash tidak pernah ditanam di aplikasi; [UpstashTranslatorCache]
///   hanya untuk injeksi sisi proxy/server owner. Gerbang aktivasi secret.
/// - Rate-limit habis / gate tertutup / semua provider gagal = gagal jujur
///   (exception bertipe), tidak pernah teks sumber menyamar hasil terjemahan.
/// - Cache bersama hanya untuk konten publik; kunci = SHA-256, teks mentah
///   tidak menjadi kunci dan tidak ditulis ke log.

enum TranslatorProviderKind { googleTranslateApiX, deepTranslator, lingva }

class TranslatorResult {
  const TranslatorResult({
    required this.text,
    required this.provider,
    required this.cached,
  });

  final String text;

  /// Nama provider yang benar-benar menjawab, atau 'cache'.
  final String provider;
  final bool cached;
}

class TranslatorBlocked implements Exception {
  const TranslatorBlocked();
  @override
  String toString() => 'TranslatorBlocked: gate tertutup (fail-closed)';
}

class TranslatorRateLimited implements Exception {
  const TranslatorRateLimited(this.retryAfter);
  final Duration retryAfter;
  @override
  String toString() => 'TranslatorRateLimited: coba lagi $retryAfter';
}

class TranslatorUnavailable implements Exception {
  const TranslatorUnavailable(this.attemptedProviders);
  final List<String> attemptedProviders;
  @override
  String toString() =>
      'TranslatorUnavailable: semua provider gagal $attemptedProviders';
}

class TranslatorInvalidRequest implements Exception {
  const TranslatorInvalidRequest(this.reason);
  final String reason;
  @override
  String toString() => 'TranslatorInvalidRequest: $reason';
}

/// Satu adapter provider translator milik owner.
abstract class TranslatorProvider {
  String get name;
  Future<String> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
  });
}

bool _isAllowedBaseUrl(String baseUrl) {
  final uri = Uri.tryParse(baseUrl);
  if (uri == null || uri.host.isEmpty) return false;
  if (uri.scheme == 'https') return true;
  return uri.scheme == 'http' &&
      (uri.host == 'localhost' || uri.host == '127.0.0.1');
}

String _joinUrl(String base, String path) =>
    '${base.replaceAll(RegExp(r'/+$'), '')}$path';

/// Adapter HTTP generik untuk layanan translator owner sendiri.
///
/// Kontrak:
/// - google-translate-api-x / deep-translator: `POST {base}/translate`
///   body `{text, source, target}`; respons JSON memuat salah satu dari
///   `text`, `translation`, `translated_text`, `translatedText`.
/// - Lingva: `GET {base}/api/v1/{source}/{target}/{text}`; respons
///   `{translation: ...}`.
class HttpTranslatorProvider implements TranslatorProvider {
  HttpTranslatorProvider({
    required this.kind,
    required String baseUrl,
    Dio? dio,
    this.timeout = const Duration(seconds: 8),
  })  : _baseUrl = baseUrl,
        _dio = dio ?? Dio();

  final TranslatorProviderKind kind;
  final String _baseUrl;
  final Dio _dio;
  final Duration timeout;

  @override
  String get name => switch (kind) {
        TranslatorProviderKind.googleTranslateApiX => 'google-translate-api-x',
        TranslatorProviderKind.deepTranslator => 'deep-translator',
        TranslatorProviderKind.lingva => 'lingva',
      };

  bool get isConfigured => _isAllowedBaseUrl(_baseUrl);

  @override
  Future<String> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    if (!isConfigured) {
      throw const TranslatorInvalidRequest('provider belum dikonfigurasi');
    }
    final options = Options(
      responseType: ResponseType.json,
      connectTimeout: timeout,
      receiveTimeout: timeout,
      validateStatus: (status) => status != null && status < 500,
    );
    final Response<Object?> response;
    if (kind == TranslatorProviderKind.lingva) {
      final encoded = Uri.encodeComponent(text);
      response = await _dio.get<Object?>(
        _joinUrl(
          _baseUrl,
          '/api/v1/$sourceLanguage/$targetLanguage/$encoded',
        ),
        options: options,
      );
    } else {
      response = await _dio.post<Object?>(
        _joinUrl(_baseUrl, '/translate'),
        data: {
          'text': text,
          'source': sourceLanguage,
          'target': targetLanguage,
        },
        options: options,
      );
    }
    if (response.statusCode != 200) {
      throw TranslatorUnavailable([name]);
    }
    final data = response.data;
    if (data is Map) {
      for (final key in const [
        'translation',
        'translated_text',
        'translatedText',
        'text',
      ]) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) return value;
      }
    }
    throw const FormatException('Respons translator tidak dikenal');
  }
}

/// Cache hasil terjemahan. Kunci tidak pernah memuat teks mentah.
abstract class TranslatorCache {
  Future<TranslatorResult?> get(String key);
  Future<void> put(String key, TranslatorResult result);
}

String translatorCacheKey({
  required String text,
  required String sourceLanguage,
  required String targetLanguage,
}) {
  final normalized = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  final digest = sha256.convert(
    utf8.encode('tr:v1|$sourceLanguage|$targetLanguage|$normalized'),
  );
  return 'tr:v1:$digest';
}

class _CacheEntry {
  const _CacheEntry(this.result, this.expiresAt);
  final TranslatorResult result;
  final DateTime expiresAt;
}

/// LRU memori dengan TTL; lapisan pertama, selalu tersedia.
class MemoryTranslatorCache implements TranslatorCache {
  MemoryTranslatorCache({
    this.maxEntries = 500,
    this.ttl = const Duration(days: 7),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final int maxEntries;
  final Duration ttl;
  final DateTime Function() _now;
  final Map<String, _CacheEntry> _entries = {};

  @override
  Future<TranslatorResult?> get(String key) async {
    final entry = _entries.remove(key);
    if (entry == null) return null;
    if (_now().isAfter(entry.expiresAt)) return null;
    _entries[key] = entry; // LRU touch
    return TranslatorResult(
      text: entry.result.text,
      provider: entry.result.provider,
      cached: true,
    );
  }

  @override
  Future<void> put(String key, TranslatorResult result) async {
    _entries.remove(key);
    _entries[key] = _CacheEntry(result, _now().add(ttl));
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }
}

/// Cache Upstash Redis / Vercel KV penggantinya lewat REST API.
///
/// Token hanya boleh hidup di proxy/server owner — jangan tanam di APK.
/// Aktivasi = gerbang secret owner; tanpa token kelas ini tidak dibuat.
/// Error cache = degradasi tanpa-cache (miss), bukan error ke pengguna.
class UpstashTranslatorCache implements TranslatorCache {
  UpstashTranslatorCache({
    required String restUrl,
    required String restToken,
    Dio? dio,
    this.ttl = const Duration(days: 7),
    this.timeout = const Duration(seconds: 3),
  })  : _restUrl = restUrl,
        _restToken = restToken,
        _dio = dio ?? Dio() {
    if (!_isAllowedBaseUrl(restUrl) || restToken.isEmpty) {
      throw const TranslatorInvalidRequest(
        'Upstash cache butuh REST URL HTTPS + token server',
      );
    }
  }

  final String _restUrl;
  final String _restToken;
  final Dio _dio;
  final Duration ttl;
  final Duration timeout;

  Options get _options => Options(
        headers: {'Authorization': 'Bearer $_restToken'},
        responseType: ResponseType.json,
        connectTimeout: timeout,
        receiveTimeout: timeout,
        validateStatus: (status) => status != null && status < 500,
      );

  @override
  Future<TranslatorResult?> get(String key) async {
    try {
      final response = await _dio.get<Object?>(
        _joinUrl(_restUrl, '/get/${Uri.encodeComponent(key)}'),
        options: _options,
      );
      if (response.statusCode != 200) return null;
      final data = response.data;
      final raw = data is Map ? data['result'] : null;
      if (raw is! String || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map &&
          decoded['text'] is String &&
          (decoded['text'] as String).isNotEmpty) {
        return TranslatorResult(
          text: decoded['text'] as String,
          provider: decoded['provider']?.toString() ?? 'cache',
          cached: true,
        );
      }
      return null;
    } catch (_) {
      return null; // degradasi tanpa-cache, jujur di laporan ronde
    }
  }

  @override
  Future<void> put(String key, TranslatorResult result) async {
    try {
      await _dio.post<Object?>(
        _joinUrl(_restUrl, '/set/${Uri.encodeComponent(key)}'),
        data: jsonEncode({'text': result.text, 'provider': result.provider}),
        queryParameters: {'EX': ttl.inSeconds},
        options: _options.copyWith(
          contentType: Headers.textPlainContentType,
        ),
      );
    } catch (e) {
      // Tulis cache gagal tidak boleh menggagalkan terjemahan.
      ErrorReporting.warning(
        'swallowed ${e.runtimeType} in UpstashTranslatorCache.put',
        context: 'translator',
      );
    }
  }
}

/// Cache bersama lewat proxy owner (MB7 aktivasi).
///
/// Aplikasi hanya memegang URL proxy HTTPS milik owner — token
/// Upstash/KV tetap di sisi proxy, tidak pernah di APK. Kontrak:
/// `GET {base}/cache/{key}` -> 200 `{text, provider}` / 404 miss;
/// `PUT {base}/cache/{key}` body `{text, provider}`. Kunci wajib
/// bentuk hash `tr:v1:<sha256hex>`; kunci lain ditolak sebelum
/// jaringan supaya teks mentah tidak pernah jadi path. Error =
/// degradasi tanpa-cache (miss), bukan error ke pengguna.
class ProxyTranslatorCache implements TranslatorCache {
  ProxyTranslatorCache({
    required String baseUrl,
    Dio? dio,
    this.timeout = const Duration(seconds: 3),
  })  : _baseUrl = baseUrl,
        _dio = dio ?? Dio() {
    if (!_isAllowedBaseUrl(baseUrl)) {
      throw const TranslatorInvalidRequest(
        'cache proxy butuh base URL HTTPS owner',
      );
    }
  }

  static final RegExp _keyShape = RegExp(r'^tr:v1:[0-9a-f]{64}$');
  static const int maxCachedChars = 20000;

  final String _baseUrl;
  final Dio _dio;
  final Duration timeout;

  Options get _options => Options(
        responseType: ResponseType.json,
        connectTimeout: timeout,
        receiveTimeout: timeout,
        validateStatus: (status) => status != null && status < 500,
      );

  @override
  Future<TranslatorResult?> get(String key) async {
    if (!_keyShape.hasMatch(key)) return null;
    try {
      final response = await _dio.get<Object?>(
        _joinUrl(_baseUrl, '/cache/${Uri.encodeComponent(key)}'),
        options: _options,
      );
      if (response.statusCode != 200) return null;
      final data = response.data;
      if (data is Map &&
          data['text'] is String &&
          (data['text'] as String).isNotEmpty &&
          (data['text'] as String).length <= maxCachedChars) {
        return TranslatorResult(
          text: data['text'] as String,
          provider: data['provider']?.toString() ?? 'cache',
          cached: true,
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> put(String key, TranslatorResult result) async {
    if (!_keyShape.hasMatch(key) ||
        result.text.isEmpty ||
        result.text.length > maxCachedChars) {
      return;
    }
    try {
      await _dio.put<Object?>(
        _joinUrl(_baseUrl, '/cache/${Uri.encodeComponent(key)}'),
        data: {'text': result.text, 'provider': result.provider},
        options: _options,
      );
    } catch (e) {
      // Tulis cache gagal tidak boleh menggagalkan terjemahan.
      ErrorReporting.warning(
        'swallowed ${e.runtimeType} in ProxyTranslatorCache.put',
        context: 'translator',
      );
    }
  }
}

/// Dua lapis: memori dulu, proxy bersama sesudahnya; hit proxy
/// mengisi memori, tulis menembus kedua lapis.
class TieredTranslatorCache implements TranslatorCache {
  TieredTranslatorCache({required this.memory, required this.shared});

  final TranslatorCache memory;
  final TranslatorCache shared;

  @override
  Future<TranslatorResult?> get(String key) async {
    final hit = await memory.get(key);
    if (hit != null) return hit;
    final sharedHit = await shared.get(key);
    if (sharedHit != null) await memory.put(key, sharedHit);
    return sharedHit;
  }

  @override
  Future<void> put(String key, TranslatorResult result) async {
    await memory.put(key, result);
    await shared.put(key, result);
  }
}

/// Token bucket request + kuota karakter harian. Habis = fail-closed.
class TranslatorRateLimiter {
  TranslatorRateLimiter({
    this.requestsPerMinute = 60,
    this.charsPerDay = 200000,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _tokens = requestsPerMinute.toDouble();
    _lastRefill = _now();
    _dayStart = _startOfDay(_now());
  }

  final int requestsPerMinute;
  final int charsPerDay;
  final DateTime Function() _now;

  late double _tokens;
  late DateTime _lastRefill;
  late DateTime _dayStart;
  int _charsToday = 0;

  static DateTime _startOfDay(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Lempar [TranslatorRateLimited] bila kuota habis; tidak ada bypass.
  void acquire(int charCount) {
    final now = _now();
    if (!now.isBefore(_dayStart.add(const Duration(days: 1)))) {
      _dayStart = _startOfDay(now);
      _charsToday = 0;
    }
    final elapsedSeconds = now.difference(_lastRefill).inMilliseconds / 1000;
    if (elapsedSeconds > 0) {
      _tokens = (_tokens + elapsedSeconds * requestsPerMinute / 60)
          .clamp(0, requestsPerMinute.toDouble());
      _lastRefill = now;
    }
    if (_charsToday + charCount > charsPerDay) {
      throw TranslatorRateLimited(
        _dayStart.add(const Duration(days: 1)).difference(now),
      );
    }
    if (_tokens < 1) {
      final deficitSeconds = (1 - _tokens) * 60 / requestsPerMinute;
      throw TranslatorRateLimited(
        Duration(milliseconds: (deficitSeconds * 1000).ceil()),
      );
    }
    _tokens -= 1;
    _charsToday += charCount;
  }
}

class _Breaker {
  int consecutiveFailures = 0;
  DateTime? openUntil;
}

/// Rantai: gate → validasi → cache (konten publik) → rate-limit →
/// provider berurutan dengan circuit breaker → tulis cache.
class TranslatorChain {
  TranslatorChain({
    required List<TranslatorProvider> providers,
    TranslatorCache? cache,
    TranslatorRateLimiter? rateLimiter,
    bool Function()? isAllowed,
    this.providerTimeout = const Duration(seconds: 8),
    this.breakerThreshold = 3,
    this.breakerCooldown = const Duration(minutes: 5),
    DateTime Function()? now,
  })  : _providers = List.unmodifiable(providers),
        _cache = cache,
        _rateLimiter = rateLimiter ?? TranslatorRateLimiter(now: now),
        _isAllowed = isAllowed,
        _now = now ?? DateTime.now;

  final List<TranslatorProvider> _providers;
  final TranslatorCache? _cache;
  final TranslatorRateLimiter _rateLimiter;
  final bool Function()? _isAllowed;
  final Duration providerTimeout;
  final int breakerThreshold;
  final Duration breakerCooldown;
  final DateTime Function() _now;
  final Map<String, _Breaker> _breakers = {};

  static const int maxCharsPerRequest = 20000;
  static final RegExp _languageCode = RegExp(r'^[a-zA-Z]{2,3}(-[a-zA-Z0-9]{2,8})?$');

  bool get hasProviders => _providers.isNotEmpty;
  List<String> get providerNames => [for (final p in _providers) p.name];

  /// Bangun dari dart-define URL saja (tanpa secret apa pun di aplikasi).
  /// Provider tanpa URL = tidak ikut rantai (fail-closed, bukan publik).
  factory TranslatorChain.fromEnvironment({bool Function()? isAllowed}) {
    const googleXUrl = String.fromEnvironment('TRANSLATOR_GOOGLE_X_BASE_URL');
    const deepUrl = String.fromEnvironment('TRANSLATOR_DEEP_BASE_URL');
    const lingvaUrl = String.fromEnvironment('TRANSLATOR_LINGVA_BASE_URL');
    const cacheProxyUrl =
        String.fromEnvironment('TRANSLATOR_CACHE_PROXY_BASE_URL');
    final providers = <TranslatorProvider>[
      if (googleXUrl.isNotEmpty)
        HttpTranslatorProvider(
          kind: TranslatorProviderKind.googleTranslateApiX,
          baseUrl: googleXUrl,
        ),
      if (deepUrl.isNotEmpty)
        HttpTranslatorProvider(
          kind: TranslatorProviderKind.deepTranslator,
          baseUrl: deepUrl,
        ),
      if (lingvaUrl.isNotEmpty)
        HttpTranslatorProvider(
          kind: TranslatorProviderKind.lingva,
          baseUrl: lingvaUrl,
        ),
    ];
    final memory = MemoryTranslatorCache();
    TranslatorCache cache = memory;
    if (cacheProxyUrl.isNotEmpty) {
      try {
        cache = TieredTranslatorCache(
          memory: memory,
          shared: ProxyTranslatorCache(baseUrl: cacheProxyUrl),
        );
      } on TranslatorInvalidRequest {
        cache = memory; // URL proxy tidak valid = memori saja, jujur
      }
    }
    return TranslatorChain(
      providers: providers,
      cache: cache,
      isAllowed: isAllowed,
    );
  }

  Future<TranslatorResult> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
    bool publicContent = false,
  }) async {
    if (_isAllowed != null && !_isAllowed()) {
      throw const TranslatorBlocked();
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const TranslatorInvalidRequest('teks kosong');
    }
    if (trimmed.length > maxCharsPerRequest) {
      throw const TranslatorInvalidRequest('teks melebihi batas karakter');
    }
    if (targetLanguage == 'auto' ||
        !_languageCode.hasMatch(targetLanguage) ||
        (sourceLanguage != 'auto' &&
            !_languageCode.hasMatch(sourceLanguage))) {
      throw const TranslatorInvalidRequest('kode bahasa tidak valid');
    }
    if (_providers.isEmpty) {
      throw const TranslatorUnavailable([]);
    }

    final cacheKey = translatorCacheKey(
      text: trimmed,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
    );
    if (publicContent && _cache != null) {
      final hit = await _cache.get(cacheKey);
      if (hit != null) return hit;
    }

    _rateLimiter.acquire(trimmed.length);

    final attempted = <String>[];
    for (final provider in _providers) {
      final breaker = _breakers.putIfAbsent(provider.name, _Breaker.new);
      if (breaker.openUntil != null && _now().isBefore(breaker.openUntil!)) {
        continue;
      }
      attempted.add(provider.name);
      try {
        final translated = await provider
            .translate(
              trimmed,
              sourceLanguage: sourceLanguage,
              targetLanguage: targetLanguage,
            )
            .timeout(providerTimeout);
        if (translated.trim().isEmpty) {
          throw const FormatException('hasil kosong');
        }
        breaker.consecutiveFailures = 0;
        breaker.openUntil = null;
        final result = TranslatorResult(
          text: translated,
          provider: provider.name,
          cached: false,
        );
        if (publicContent && _cache != null) {
          await _cache.put(cacheKey, result);
        }
        return result;
      } catch (_) {
        breaker.consecutiveFailures += 1;
        if (breaker.consecutiveFailures >= breakerThreshold) {
          breaker.openUntil = _now().add(breakerCooldown);
        }
        // Lanjut fallback berikutnya; error provider tidak membocorkan teks.
      }
    }
    throw TranslatorUnavailable(attempted);
  }
}
