import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/translation/translator_chain.dart';

Dio _dio(void Function(RequestOptions, RequestInterceptorHandler) onRequest) {
  final dio = Dio();
  dio.interceptors.add(InterceptorsWrapper(onRequest: onRequest));
  return dio;
}

void main() {
  final key = translatorCacheKey(
      text: 'Hello world', sourceLanguage: 'en', targetLanguage: 'es');

  test('MB7 proxy: hit mengembalikan hasil cache, kunci hash saja', () async {
    late RequestOptions seen;
    final cache = ProxyTranslatorCache(
      baseUrl: 'https://proxy.example',
      dio: _dio((options, handler) {
        seen = options;
        handler.resolve(Response<dynamic>(
          requestOptions: options,
          data: {'text': 'Hola mundo', 'provider': 'lingva'},
          statusCode: 200,
        ));
      }),
    );
    final hit = await cache.get(key);
    expect(hit?.text, 'Hola mundo');
    expect(hit?.cached, isTrue);
    expect(seen.uri.path, contains(Uri.encodeComponent(key)));
    expect(seen.uri.toString(), isNot(contains('Hello')));
    expect(seen.headers.containsKey('Authorization'), isFalse);
  });

  test('MB7 proxy: miss/error degradasi null, kunci mentah ditolak',
      () async {
    var calls = 0;
    final cache = ProxyTranslatorCache(
      baseUrl: 'https://proxy.example',
      dio: _dio((options, handler) {
        calls++;
        handler.resolve(Response<dynamic>(
            requestOptions: options, data: null, statusCode: 404));
      }),
    );
    expect(await cache.get(key), isNull);
    expect(await cache.get('Hello world'), isNull);
    expect(calls, 1);
  });

  test('MB7 proxy: base URL non-HTTPS ditolak', () {
    expect(
      () => ProxyTranslatorCache(baseUrl: 'http://proxy.example'),
      throwsA(isA<TranslatorInvalidRequest>()),
    );
  });

  test('MB7 tiered: hit proxy mengisi memori, tulis dua lapis', () async {
    final memory = MemoryTranslatorCache();
    final shared = MemoryTranslatorCache();
    await shared.put(
        key,
        const TranslatorResult(
            text: 'Hola', provider: 'deep', cached: false));
    final tiered = TieredTranslatorCache(memory: memory, shared: shared);
    expect((await tiered.get(key))?.text, 'Hola');
    expect((await memory.get(key))?.text, 'Hola');
    final key2 = translatorCacheKey(
        text: 'Bye', sourceLanguage: 'en', targetLanguage: 'es');
    await tiered.put(
        key2,
        const TranslatorResult(
            text: 'Adios', provider: 'deep', cached: false));
    expect((await shared.get(key2))?.text, 'Adios');
  });
}
