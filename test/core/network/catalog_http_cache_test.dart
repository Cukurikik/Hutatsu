import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/network/catalog_http_cache.dart';
import 'package:hutatsu/core/time/clock.dart';

/// Audit skills B2 sisa: bounded HTTP cache for public catalogue
/// GETs. Scripted adapter + FakeClock — no network, no sleeping.
class _Adapter implements HttpClientAdapter {
  _Adapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options, int call)
  _handler;
  final List<RequestOptions> requests = [];

  int get calls => requests.length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return _handler(options, requests.length - 1);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(
  Object body, {
  int status = 200,
  Map<String, List<String>> headers = const {},
}) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
    ...headers,
  },
);

DioException _offline(RequestOptions options) => DioException(
  requestOptions: options,
  type: DioExceptionType.connectionError,
);

void main() {
  late Directory dir;
  var boxCounter = 0;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('catalog_http_cache_test');
    Hive.init(dir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<({Dio dio, CatalogHttpCache cache, String boxName})> harness({
    required _Adapter adapter,
    required String? Function() scope,
    required FakeClock clock,
    int maxEntries = CatalogHttpCache.defaultMaxEntries,
    int maxBodyBytes = CatalogHttpCache.defaultMaxBodyBytes,
  }) async {
    final boxName = 'catalog_test_${boxCounter++}';
    await Hive.openBox<dynamic>(boxName);
    final cache = CatalogHttpCache(
      scope: scope,
      clock: clock,
      boxName: boxName,
      maxEntries: maxEntries,
      maxBodyBytes: maxBodyBytes,
    );
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(cache);
    return (dio: dio, cache: cache, boxName: boxName);
  }

  const url = 'https://api.themoviedb.org/3/movie/popular';

  test('fresh hit skips network; api_key and scope never stored', () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    final adapter = _Adapter((o, c) async => _json({'page': 1}));
    final h = await harness(
      adapter: adapter,
      scope: () => 'owner-a:profile-1',
      clock: clock,
    );
    final first = await h.dio.get<dynamic>(
      url,
      queryParameters: {'api_key': 'SECRET-ONE', 'language': 'id-ID'},
    );
    expect(first.extra[CatalogHttpCache.freshnessExtra], isNull);
    // A different api_key value is the same catalogue address.
    final second = await h.dio.get<dynamic>(
      url,
      queryParameters: {'language': 'id-ID', 'api_key': 'SECRET-TWO'},
    );
    expect(adapter.calls, 1);
    expect(second.extra[CatalogHttpCache.freshnessExtra], 'fresh');
    expect((second.data as Map)['page'], 1);
    final box = Hive.box<dynamic>(h.boxName);
    final dumped = '${box.keys} ${box.values}';
    expect(dumped, isNot(contains('SECRET')));
    expect(dumped, isNot(contains('owner-a')));
    expect(dumped, isNot(contains('api_key')));
  });

  test('fresh hits do not restart the ttl', () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    final adapter = _Adapter((o, c) async => _json({'call': c}));
    final h = await harness(
      adapter: adapter,
      scope: () => 'owner-a:p1',
      clock: clock,
    );
    await h.dio.get<dynamic>(url);
    clock.advance(const Duration(hours: 5));
    final hit = await h.dio.get<dynamic>(url);
    expect(hit.extra[CatalogHttpCache.freshnessExtra], 'fresh');
    expect(adapter.calls, 1);
    clock.advance(const Duration(hours: 2)); // 7h from fetch, 2h from hit
    await h.dio.get<dynamic>(url);
    expect(adapter.calls, 2, reason: 'ttl runs from fetch, not from hit');
  });

  test('closed gate (Kids/incognito/unloaded) bypasses read and write',
      () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    String? scope = 'owner-a:adult';
    final adapter = _Adapter((o, c) async => _json({'call': c}));
    final h = await harness(adapter: adapter, scope: () => scope, clock: clock);
    await h.dio.get<dynamic>(url);
    expect(adapter.calls, 1);
    scope = null; // Kids / incognito / identity unloaded.
    final gated = await h.dio.get<dynamic>(url);
    expect(adapter.calls, 2, reason: 'cached adult entry must not serve');
    expect(gated.extra[CatalogHttpCache.freshnessExtra], isNull);
    expect(Hive.box<dynamic>(h.boxName).length, 1);
  });

  test('scopes are isolated and purgeScope removes only its own', () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    var scope = 'owner-a:p1';
    final adapter = _Adapter((o, c) async => _json({'call': c}));
    final h = await harness(adapter: adapter, scope: () => scope, clock: clock);
    await h.dio.get<dynamic>(url);
    scope = 'owner-b:p1';
    await h.dio.get<dynamic>(url);
    expect(adapter.calls, 2, reason: 'other identity must not hit');
    await h.cache.purgeScope('owner-a:p1');
    scope = 'owner-a:p1';
    await h.dio.get<dynamic>(url);
    expect(adapter.calls, 3, reason: 'purged scope refetches');
    scope = 'owner-b:p1';
    final hit = await h.dio.get<dynamic>(url);
    expect(adapter.calls, 3, reason: 'other scope untouched by purge');
    expect(hit.extra[CatalogHttpCache.freshnessExtra], 'fresh');
  });

  test('stale entry serves labelled offline and on 5xx, not on 404',
      () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    var mode = 'ok';
    final adapter = _Adapter((o, c) async {
      if (mode == 'offline') throw _offline(o);
      if (mode == '500') return _json({'e': 1}, status: 500);
      if (mode == '404') return _json({'e': 1}, status: 404);
      return _json({'page': 7});
    });
    final h = await harness(
      adapter: adapter,
      scope: () => 'owner-a:p1',
      clock: clock,
    );
    await h.dio.get<dynamic>(url);
    clock.advance(const Duration(hours: 7)); // past 6h ttl
    mode = 'offline';
    final stale = await h.dio.get<dynamic>(url);
    expect(stale.extra[CatalogHttpCache.freshnessExtra], 'stale');
    expect(
      stale.extra[CatalogHttpCache.fetchedAtExtra],
      DateTime.utc(2026, 12, 19, 12).millisecondsSinceEpoch,
    );
    mode = '500';
    final stale500 = await h.dio.get<dynamic>(url);
    expect(stale500.extra[CatalogHttpCache.freshnessExtra], 'stale');
    mode = '404';
    await expectLater(
      h.dio.get<dynamic>(url),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          404,
        ),
      ),
    );
  });

  test('entry older than staleMax is not served and is purged', () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    var offline = false;
    final adapter = _Adapter((o, c) async {
      if (offline) throw _offline(o);
      return _json({'page': 1});
    });
    final h = await harness(
      adapter: adapter,
      scope: () => 'owner-a:p1',
      clock: clock,
    );
    await h.dio.get<dynamic>(url);
    clock.advance(const Duration(days: 8));
    offline = true;
    await expectLater(h.dio.get<dynamic>(url), throwsA(isA<DioException>()));
    expect(Hive.box<dynamic>(h.boxName).isEmpty, isTrue);
  });

  test('429 starts cooldown: stale served, no request leaves device',
      () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    var limited = false;
    String? scope = 'owner-a:p1';
    final adapter = _Adapter((o, c) async {
      if (limited) {
        return _json(
          {'e': 'slow down'},
          status: 429,
          headers: {
            'retry-after': ['120'],
          },
        );
      }
      return _json({'page': 3});
    });
    final h = await harness(adapter: adapter, scope: () => scope, clock: clock);
    await h.dio.get<dynamic>(url);
    clock.advance(const Duration(hours: 7));
    limited = true;
    final stale = await h.dio.get<dynamic>(url);
    expect(stale.extra[CatalogHttpCache.freshnessExtra], 'stale');
    final callsAfter429 = adapter.calls;
    final cooled = await h.dio.get<dynamic>(url);
    expect(adapter.calls, callsAfter429, reason: 'cooldown blocks request');
    expect(cooled.extra[CatalogHttpCache.freshnessExtra], 'stale');
    // A scope with no entry gets an honest synthetic 429, still
    // without a request.
    scope = 'owner-b:p1';
    await expectLater(
      h.dio.get<dynamic>(url),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          429,
        ),
      ),
    );
    expect(adapter.calls, callsAfter429);
    // After cooldown the network is tried again.
    clock.advance(const Duration(seconds: 121));
    limited = false;
    scope = 'owner-a:p1';
    await h.dio.get<dynamic>(url);
    expect(adapter.calls, callsAfter429 + 1);
  });

  test('search, query param, POST, auth header, extension extra ineligible',
      () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    final adapter = _Adapter((o, c) async => _json({'call': c}));
    final h = await harness(
      adapter: adapter,
      scope: () => 'owner-a:p1',
      clock: clock,
    );
    await h.dio.get<dynamic>(
      'https://api.themoviedb.org/3/search/multi',
      queryParameters: {'query': 'secret search'},
    );
    await h.dio.get<dynamic>(
      url,
      queryParameters: {'query': 'secret search'},
    );
    await h.dio.post<dynamic>(url, data: const {});
    await h.dio.get<dynamic>(
      url,
      options: Options(headers: {'Authorization': 'Bearer x'}),
    );
    await h.dio.get<dynamic>(
      url,
      options: Options(extra: {'hutatsu.nuvioScraper': true}),
    );
    await h.dio.get<dynamic>(
      'https://graphql.anilist.co/3/movie/popular',
    );
    expect(adapter.calls, 6);
    expect(Hive.box<dynamic>(h.boxName).isEmpty, isTrue);
  });

  test('no-store never stored; max-age=0 revalidates but stale-serves',
      () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    var mode = 'no-store';
    final adapter = _Adapter((o, c) async {
      if (mode == 'offline') throw _offline(o);
      return _json(
        {'call': c},
        headers: {
          'cache-control': [
            mode == 'no-store' ? 'no-store' : 'public, max-age=0',
          ],
        },
      );
    });
    final h = await harness(
      adapter: adapter,
      scope: () => 'owner-a:p1',
      clock: clock,
    );
    await h.dio.get<dynamic>(url);
    await h.dio.get<dynamic>(url);
    expect(adapter.calls, 2, reason: 'no-store refetches');
    mode = 'max-age-0';
    await h.dio.get<dynamic>(url);
    await h.dio.get<dynamic>(url);
    expect(adapter.calls, 4, reason: 'max-age=0 is never fresh');
    mode = 'offline';
    final stale = await h.dio.get<dynamic>(url);
    expect(stale.extra[CatalogHttpCache.freshnessExtra], 'stale');
  });

  test('ETag revalidation: 304 restarts freshness without a body',
      () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    final adapter = _Adapter((o, c) async {
      if (o.headers['If-None-Match'] == '"v1"') {
        return ResponseBody.fromString('', 304);
      }
      return _json(
        {'page': 9},
        headers: {
          'etag': ['"v1"'],
        },
      );
    });
    final h = await harness(
      adapter: adapter,
      scope: () => 'owner-a:p1',
      clock: clock,
    );
    await h.dio.get<dynamic>(url);
    clock.advance(const Duration(hours: 7));
    final revalidated = await h.dio.get<dynamic>(url);
    expect(adapter.calls, 2);
    expect(revalidated.extra[CatalogHttpCache.freshnessExtra], 'revalidated');
    expect((revalidated.data as Map)['page'], 9);
    final fresh = await h.dio.get<dynamic>(url);
    expect(adapter.calls, 2, reason: '304 restarted the ttl');
    expect(fresh.extra[CatalogHttpCache.freshnessExtra], 'fresh');
  });

  test('entry cap evicts oldest; oversize body is not stored', () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    final adapter = _Adapter((o, c) async => _json({'path': o.uri.path}));
    final h = await harness(
      adapter: adapter,
      scope: () => 'owner-a:p1',
      clock: clock,
      maxEntries: 2,
    );
    for (final path in ['popular', 'top_rated', 'upcoming']) {
      clock.advance(const Duration(seconds: 1));
      await h.dio.get<dynamic>('https://api.themoviedb.org/3/movie/$path');
    }
    expect(Hive.box<dynamic>(h.boxName).length, 2);
    await h.dio.get<dynamic>(url); // popular was evicted
    expect(adapter.calls, 4);

    final small = await harness(
      adapter: _Adapter((o, c) async => _json({'blob': 'x' * 500})),
      scope: () => 'owner-a:p1',
      clock: clock,
      maxBodyBytes: 64,
    );
    await small.dio.get<dynamic>(url);
    expect(Hive.box<dynamic>(small.boxName).isEmpty, isTrue);
  });

  test('gate closing mid-flight prevents storing the response', () async {
    final clock = FakeClock(DateTime.utc(2026, 12, 19, 12));
    String? scope = 'owner-a:p1';
    final adapter = _Adapter((o, c) async {
      scope = null; // incognito switched on while in flight
      return _json({'page': 1});
    });
    final h = await harness(adapter: adapter, scope: () => scope, clock: clock);
    final res = await h.dio.get<dynamic>(url);
    expect(res.statusCode, 200);
    expect(Hive.box<dynamic>(h.boxName).isEmpty, isTrue);
  });

  test('keyFor normalises fallback host and rejects unsafe addresses', () {
    const scope = 'owner-a:p1';
    final primary = CatalogHttpCache.keyFor(
      scope,
      Uri.parse('$url?language=id-ID&api_key=SECRET'),
    );
    final fallback = CatalogHttpCache.keyFor(
      scope,
      Uri.parse(
        'https://api.tmdb.org/3/movie/popular?api_key=OTHER&language=id-ID',
      ),
    );
    expect(primary, isNotNull);
    expect(fallback, primary);
    expect(primary, isNot(contains('SECRET')));
    for (final bad in [
      'http://api.themoviedb.org/3/movie/popular',
      'https://api.themoviedb.org/3/search/movie?query=x',
      'https://api.themoviedb.org/3/movie/popular?session_id=x',
      'https://api.themoviedb.org/3/account/1/lists',
      'https://example.com/3/movie/popular',
    ]) {
      expect(CatalogHttpCache.keyFor(scope, Uri.parse(bad)), isNull, reason: bad);
    }
  });
}
