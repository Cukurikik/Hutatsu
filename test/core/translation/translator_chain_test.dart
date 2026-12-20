import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/translation/translator_chain.dart';

class _FakeProvider implements TranslatorProvider {
  _FakeProvider(this.name, this._handler);
  @override
  final String name;
  final Future<String> Function() _handler;
  int calls = 0;

  @override
  Future<String> translate(
    String text, {
    required String sourceLanguage,
    required String targetLanguage,
  }) {
    calls++;
    return _handler();
  }
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._handler);
  final ResponseBody Function(RequestOptions options) _handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (requestStream != null) {
      await requestStream.drain<void>();
    }
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Dio _dioWith(_FakeAdapter adapter) => Dio()..httpClientAdapter = adapter;

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

void main() {
  group('TranslatorChain fallback berurutan', () {
    test('provider pertama gagal, kedua menjawab dan ditandai jujur',
        () async {
      final chain = TranslatorChain(providers: [
        _FakeProvider('google-translate-api-x',
            () async => throw StateError('down')),
        _FakeProvider('deep-translator', () async => 'halo'),
        _FakeProvider('lingva', () async => 'tidak dipanggil'),
      ]);
      final result = await chain.translate('hello',
          sourceLanguage: 'en', targetLanguage: 'id');
      expect(result.text, 'halo');
      expect(result.provider, 'deep-translator');
      expect(result.cached, isFalse);
    });

    test('semua gagal = TranslatorUnavailable, bukan teks sumber', () async {
      final chain = TranslatorChain(providers: [
        _FakeProvider('a', () async => throw StateError('x')),
        _FakeProvider('b', () async => ''),
      ]);
      expect(
        () => chain.translate('hello',
            sourceLanguage: 'en', targetLanguage: 'id'),
        throwsA(isA<TranslatorUnavailable>()),
      );
    });

    test('tanpa provider terkonfigurasi fail-closed', () async {
      final chain = TranslatorChain(providers: const []);
      expect(chain.hasProviders, isFalse);
      expect(
        () => chain.translate('hello',
            sourceLanguage: 'en', targetLanguage: 'id'),
        throwsA(isA<TranslatorUnavailable>()),
      );
    });

    test('gate tertutup memblokir sebelum provider/cache', () async {
      final provider = _FakeProvider('a', () async => 'halo');
      final chain = TranslatorChain(
        providers: [provider],
        cache: MemoryTranslatorCache(),
        isAllowed: () => false,
      );
      expect(
        () => chain.translate('hello',
            sourceLanguage: 'en', targetLanguage: 'id', publicContent: true),
        throwsA(isA<TranslatorBlocked>()),
      );
      expect(provider.calls, 0);
    });

    test('validasi: target auto, teks kosong, terlalu panjang ditolak',
        () async {
      final chain =
          TranslatorChain(providers: [_FakeProvider('a', () async => 'x')]);
      expect(
        () => chain.translate('hello',
            sourceLanguage: 'en', targetLanguage: 'auto'),
        throwsA(isA<TranslatorInvalidRequest>()),
      );
      expect(
        () => chain.translate('  ',
            sourceLanguage: 'en', targetLanguage: 'id'),
        throwsA(isA<TranslatorInvalidRequest>()),
      );
      expect(
        () => chain.translate('x' * 20001,
            sourceLanguage: 'en', targetLanguage: 'id'),
        throwsA(isA<TranslatorInvalidRequest>()),
      );
    });

    test('circuit breaker membuka sesudah ambang kegagalan', () async {
      var now = DateTime(2026, 12, 19, 12);
      final failing = _FakeProvider('a', () async => throw StateError('x'));
      final chain = TranslatorChain(
        providers: [failing],
        breakerThreshold: 2,
        now: () => now,
      );
      for (var i = 0; i < 2; i++) {
        await expectLater(
          chain.translate('hello', sourceLanguage: 'en', targetLanguage: 'id'),
          throwsA(isA<TranslatorUnavailable>()),
        );
      }
      expect(failing.calls, 2);
      await expectLater(
        chain.translate('hello', sourceLanguage: 'en', targetLanguage: 'id'),
        throwsA(isA<TranslatorUnavailable>()),
      );
      expect(failing.calls, 2, reason: 'breaker terbuka: tidak menembak');
      now = now.add(const Duration(minutes: 6));
      await expectLater(
        chain.translate('hello', sourceLanguage: 'en', targetLanguage: 'id'),
        throwsA(isA<TranslatorUnavailable>()),
      );
      expect(failing.calls, 3, reason: 'sesudah cooldown dicoba lagi');
    });
  });

  group('cache', () {
    test('konten publik ter-cache, provider tidak dipanggil ulang', () async {
      final provider = _FakeProvider('a', () async => 'halo');
      final chain = TranslatorChain(
        providers: [provider],
        cache: MemoryTranslatorCache(),
      );
      final first = await chain.translate('hello',
          sourceLanguage: 'en', targetLanguage: 'id', publicContent: true);
      final second = await chain.translate('hello',
          sourceLanguage: 'en', targetLanguage: 'id', publicContent: true);
      expect(first.cached, isFalse);
      expect(second.cached, isTrue);
      expect(second.text, 'halo');
      expect(provider.calls, 1);
    });

    test('konten non-publik tidak pernah masuk cache bersama', () async {
      final provider = _FakeProvider('a', () async => 'halo');
      final cache = MemoryTranslatorCache();
      final chain = TranslatorChain(providers: [provider], cache: cache);
      await chain.translate('rahasia',
          sourceLanguage: 'en', targetLanguage: 'id');
      await chain.translate('rahasia',
          sourceLanguage: 'en', targetLanguage: 'id');
      expect(provider.calls, 2);
      final key = translatorCacheKey(
          text: 'rahasia', sourceLanguage: 'en', targetLanguage: 'id');
      expect(await cache.get(key), isNull);
    });

    test('kunci cache tidak memuat teks mentah', () {
      final key = translatorCacheKey(
          text: 'teks sangat rahasia',
          sourceLanguage: 'en',
          targetLanguage: 'id');
      expect(key.contains('rahasia'), isFalse);
      expect(key, startsWith('tr:v1:'));
    });

    test('TTL memori kedaluwarsa = miss', () async {
      var now = DateTime(2026, 12, 19);
      final cache = MemoryTranslatorCache(
        ttl: const Duration(minutes: 1),
        now: () => now,
      );
      await cache.put(
        'k',
        const TranslatorResult(text: 'halo', provider: 'a', cached: false),
      );
      expect((await cache.get('k'))?.text, 'halo');
      now = now.add(const Duration(minutes: 2));
      expect(await cache.get('k'), isNull);
    });

    test('Upstash REST get/set dengan TTL dan header auth', () async {
      final adapter = _FakeAdapter((options) {
        if (options.method == 'GET') {
          return _json({
            'result': jsonEncode({'text': 'halo', 'provider': 'lingva'})
          });
        }
        return _json({'result': 'OK'});
      });
      final cache = UpstashTranslatorCache(
        restUrl: 'https://example.upstash.io',
        restToken: 'token-server',
        dio: _dioWith(adapter),
      );
      final hit = await cache.get('tr:v1:abc');
      expect(hit?.text, 'halo');
      expect(hit?.cached, isTrue);
      await cache.put(
        'tr:v1:abc',
        const TranslatorResult(text: 'halo', provider: 'lingva', cached: false),
      );
      expect(adapter.requests.length, 2);
      expect(adapter.requests.first.headers['Authorization'],
          'Bearer token-server');
      expect(adapter.requests.last.queryParameters['EX'], isNotNull);
    });

    test('Upstash error degradasi miss, bukan throw; URL http ditolak',
        () async {
      final adapter = _FakeAdapter((_) => _json({'error': 'x'}, 500));
      final cache = UpstashTranslatorCache(
        restUrl: 'https://example.upstash.io',
        restToken: 'token-server',
        dio: _dioWith(adapter),
      );
      expect(await cache.get('k'), isNull);
      expect(
        () => UpstashTranslatorCache(
            restUrl: 'http://example.com', restToken: 't'),
        throwsA(isA<TranslatorInvalidRequest>()),
      );
      expect(
        () => UpstashTranslatorCache(
            restUrl: 'https://example.com', restToken: ''),
        throwsA(isA<TranslatorInvalidRequest>()),
      );
    });
  });

  group('rate-limit fail-closed', () {
    test('bucket request habis menolak tanpa memanggil provider', () async {
      final provider = _FakeProvider('a', () async => 'halo');
      final chain = TranslatorChain(
        providers: [provider],
        rateLimiter: TranslatorRateLimiter(requestsPerMinute: 2),
      );
      await chain.translate('one', sourceLanguage: 'en', targetLanguage: 'id');
      await chain.translate('two', sourceLanguage: 'en', targetLanguage: 'id');
      expect(
        () => chain.translate('three',
            sourceLanguage: 'en', targetLanguage: 'id'),
        throwsA(isA<TranslatorRateLimited>()),
      );
      expect(provider.calls, 2);
    });

    test('kuota karakter harian habis menolak', () {
      final limiter =
          TranslatorRateLimiter(requestsPerMinute: 100, charsPerDay: 10);
      limiter.acquire(10);
      expect(() => limiter.acquire(1), throwsA(isA<TranslatorRateLimited>()));
    });
  });

  group('adapter HTTP provider owner', () {
    test('deep-translator POST /translate membaca translated_text', () async {
      final adapter =
          _FakeAdapter((_) => _json({'translated_text': 'halo'}));
      final provider = HttpTranslatorProvider(
        kind: TranslatorProviderKind.deepTranslator,
        baseUrl: 'https://translator.example.com/',
        dio: _dioWith(adapter),
      );
      final text = await provider.translate('hello',
          sourceLanguage: 'en', targetLanguage: 'id');
      expect(text, 'halo');
      expect(adapter.requests.single.uri.path, '/translate');
    });

    test('Lingva GET /api/v1 meng-encode teks', () async {
      final adapter = _FakeAdapter((_) => _json({'translation': 'halo'}));
      final provider = HttpTranslatorProvider(
        kind: TranslatorProviderKind.lingva,
        baseUrl: 'https://lingva.example.com',
        dio: _dioWith(adapter),
      );
      final text = await provider.translate('hello world?',
          sourceLanguage: 'en', targetLanguage: 'id');
      expect(text, 'halo');
      expect(adapter.requests.single.uri.path,
          '/api/v1/en/id/hello%20world%3F');
    });

    test('base URL http non-localhost / kosong = tidak terkonfigurasi',
        () async {
      final insecure = HttpTranslatorProvider(
        kind: TranslatorProviderKind.lingva,
        baseUrl: 'http://lingva.example.com',
      );
      expect(insecure.isConfigured, isFalse);
      expect(
        () => insecure.translate('hello',
            sourceLanguage: 'en', targetLanguage: 'id'),
        throwsA(isA<TranslatorInvalidRequest>()),
      );
      final empty = HttpTranslatorProvider(
        kind: TranslatorProviderKind.deepTranslator,
        baseUrl: '',
      );
      expect(empty.isConfigured, isFalse);
    });

    test('upstream 429 tidak menyamar sukses', () async {
      final adapter = _FakeAdapter((_) => _json({'error': 'slow'}, 429));
      final provider = HttpTranslatorProvider(
        kind: TranslatorProviderKind.googleTranslateApiX,
        baseUrl: 'https://translator.example.com',
        dio: _dioWith(adapter),
      );
      expect(
        () => provider.translate('hello',
            sourceLanguage: 'en', targetLanguage: 'id'),
        throwsA(isA<TranslatorUnavailable>()),
      );
    });
  });
}
