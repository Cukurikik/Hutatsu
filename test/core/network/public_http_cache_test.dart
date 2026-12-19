import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/network/public_http_cache.dart';

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._handlers);

  final List<_Handler> _handlers;
  final List<RequestOptions> requests = [];

  int get calls => requests.length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    if (_handlers.isEmpty) {
      throw StateError('unexpected network fetch #${requests.length}');
    }
    return _handlers.removeAt(0)(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(
  String body, {
  int status = 200,
  Map<String, List<String>> headers = const {},
}) {
  return ResponseBody.fromString(
    body,
    status,
    headers: {
      'content-type': ['application/json'],
      ...headers,
    },
  );
}

_Handler _ok(
  String body, {
  String cacheControl = 'public, max-age=3600',
  Map<String, List<String>> headers = const {},
  int status = 200,
}) {
  return (_) async => _json(
    body,
    status: status,
    headers: {
      'cache-control': [cacheControl],
      ...headers,
    },
  );
}

PublicHttpCacheGateContext _gate({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  String profileScope = 'profile-a',
}) {
  return PublicHttpCacheGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    profileScope: profileScope,
  );
}

final _url = Uri.parse('https://catalog.example.com/api/items?page=1');

void main() {
  group('PublicHttpCache storage and hits', () {
    test('fresh public response is served from cache on second get', () async {
      final adapter = _FakeAdapter([_ok('{"v":1}')]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      final first = await cache.get(_url, gate: _gate());
      final second = await cache.get(_url, gate: _gate());

      expect(first.disposition, PublicHttpCacheDisposition.network);
      expect(second.disposition, PublicHttpCacheDisposition.cacheHit);
      expect(second.fromCache, isTrue);
      expect(second.data, {'v': 1});
      expect(adapter.calls, 1);
    });

    test('response without cache directives is not stored', () async {
      final adapter = _FakeAdapter([
        (_) async => _json('{"v":1}'),
        (_) async => _json('{"v":2}'),
      ]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      await cache.get(_url, gate: _gate());
      final second = await cache.get(_url, gate: _gate());

      expect(second.disposition, PublicHttpCacheDisposition.network);
      expect(second.data, {'v': 2});
      expect(adapter.calls, 2);
    });

    test('etag revalidation serves cached body on 304', () async {
      final adapter = _FakeAdapter([
        _ok(
          '{"v":1}',
          cacheControl: 'public, max-age=0',
          headers: {
            'etag': ['"abc"'],
          },
        ),
        (_) async => _json(
          '',
          status: 304,
          headers: {
            'cache-control': ['public, max-age=3600'],
            'etag': ['"abc"'],
          },
        ),
      ]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      await cache.get(_url, gate: _gate());
      final second = await cache.get(_url, gate: _gate());

      expect(adapter.calls, 2);
      expect(adapter.requests[1].headers['if-none-match'], '"abc"');
      expect(second.data, {'v': 1});
    });

    test('forceRefresh skips read but stores the new response', () async {
      final adapter = _FakeAdapter([_ok('{"v":1}'), _ok('{"v":2}')]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      await cache.get(_url, gate: _gate());
      final refreshed = await cache.get(
        _url,
        gate: _gate(),
        forceRefresh: true,
      );
      final third = await cache.get(_url, gate: _gate());

      expect(refreshed.disposition, PublicHttpCacheDisposition.network);
      expect(refreshed.data, {'v': 2});
      expect(third.disposition, PublicHttpCacheDisposition.cacheHit);
      expect(third.data, {'v': 2});
      expect(adapter.calls, 2);
    });

    test('low priority entries still cache', () async {
      final adapter = _FakeAdapter([_ok('{"v":1}')]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      await cache.get(
        _url,
        gate: _gate(),
        priority: PublicHttpCachePriority.low,
      );
      final second = await cache.get(
        _url,
        gate: _gate(),
        priority: PublicHttpCachePriority.low,
      );

      expect(second.fromCache, isTrue);
      expect(adapter.calls, 1);
    });

    test('clear drops entries', () async {
      final adapter = _FakeAdapter([_ok('{"v":1}'), _ok('{"v":1}')]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      await cache.get(_url, gate: _gate());
      await cache.clear();
      final second = await cache.get(_url, gate: _gate());

      expect(second.disposition, PublicHttpCacheDisposition.network);
      expect(adapter.calls, 2);
    });
  });

  group('PublicHttpCache guarded store refusals', () {
    Future<void> expectNotStored(_Handler handler) async {
      final adapter = _FakeAdapter([handler, handler]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);
      await cache.get(_url, gate: _gate());
      final second = await cache.get(_url, gate: _gate());
      expect(second.disposition, PublicHttpCacheDisposition.network);
      expect(adapter.calls, 2);
    }

    test('private response is never stored', () async {
      await expectNotStored(_ok('{"v":1}', cacheControl: 'private, max-age=3600'));
    });

    test('no-store response is never stored', () async {
      await expectNotStored(_ok('{"v":1}', cacheControl: 'no-store'));
    });

    test('Set-Cookie response is never stored nor surfaced', () async {
      final adapter = _FakeAdapter([
        _ok(
          '{"v":1}',
          headers: {
            'set-cookie': ['session=secret; Path=/'],
            'x-internal': ['hidden'],
          },
        ),
        _ok('{"v":1}'),
      ]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      final first = await cache.get(_url, gate: _gate());
      final second = await cache.get(_url, gate: _gate());

      expect(first.headers.containsKey('set-cookie'), isFalse);
      expect(first.headers.containsKey('x-internal'), isFalse);
      expect(second.disposition, PublicHttpCacheDisposition.network);
      expect(adapter.calls, 2);
    });

    test('non-200 success status is never stored', () async {
      await expectNotStored(_ok('{"v":1}', status: 203));
    });

    test('404 is never stored and never served stale', () async {
      final adapter = _FakeAdapter([
        _ok('{"error":"missing"}', status: 404),
        _ok('{"error":"missing"}', status: 404),
      ]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      await expectLater(
        cache.get(_url, gate: _gate()),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        cache.get(_url, gate: _gate()),
        throwsA(isA<DioException>()),
      );
      expect(adapter.calls, 2);
    });

    test('Vary on Cookie is never stored', () async {
      await expectNotStored(
        _ok(
          '{"v":1}',
          headers: {
            'vary': ['Cookie'],
          },
        ),
      );
    });

    test('Vary star is never stored', () async {
      await expectNotStored(
        _ok(
          '{"v":1}',
          headers: {
            'vary': ['*'],
          },
        ),
      );
    });

    test('HTML and attachment responses are never stored', () async {
      await expectNotStored(
        (_) async => ResponseBody.fromString(
          '<html></html>',
          200,
          headers: {
            'content-type': ['text/html'],
            'cache-control': ['public, max-age=3600'],
          },
        ),
      );
      await expectNotStored(
        _ok(
          '{"v":1}',
          headers: {
            'content-disposition': ['attachment; filename="x.json"'],
          },
        ),
      );
    });

    test('must-revalidate and no-cache entries are never stored', () async {
      await expectNotStored(
        _ok('{"v":1}', cacheControl: 'public, max-age=3600, must-revalidate'),
      );
      await expectNotStored(
        _ok(
          '{"v":1}',
          cacheControl: 'public, no-cache',
          headers: {
            'etag': ['"abc"'],
          },
        ),
      );
    });

    test('future Date header poisoning is refused', () async {
      await expectNotStored(
        _ok(
          '{"v":1}',
          headers: {
            'date': ['Wed, 01 Jan 2031 00:00:00 GMT'],
          },
        ),
      );
    });

    test('ancient Last-Modified heuristic freshness is refused', () async {
      final adapter = _FakeAdapter([
        (_) async => _json(
          '{"v":1}',
          headers: {
            'last-modified': ['Wed, 01 Jan 2020 00:00:00 GMT'],
          },
        ),
        (_) async => _json(
          '{"v":1}',
          headers: {
            'last-modified': ['Wed, 01 Jan 2020 00:00:00 GMT'],
          },
        ),
      ]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);
      final noQuery = Uri.parse('https://catalog.example.com/api/items');
      await cache.get(noQuery, gate: _gate());
      final second = await cache.get(noQuery, gate: _gate());
      expect(second.disposition, PublicHttpCacheDisposition.network);
      expect(adapter.calls, 2);
    });

    test('multi-year max-age poisoning is refused', () async {
      await expectNotStored(
        _ok('{"v":1}', cacheControl: 'public, max-age=315360000'),
      );
    });

    test('oversized entry is refused', () async {
      final big = jsonEncode({'v': 'x' * 4096});
      final adapter = _FakeAdapter([_ok(big), _ok(big)]);
      final cache = PublicHttpCache(adapter: adapter, maxEntryBytes: 1024);
      addTearDown(cache.dispose);

      await cache.get(_url, gate: _gate());
      final second = await cache.get(_url, gate: _gate());

      expect(second.disposition, PublicHttpCacheDisposition.network);
      expect(adapter.calls, 2);
    });

    test('redirected response is not cached under the original key', () async {
      Future<ResponseBody> redirecting(RequestOptions _) async => ResponseBody(
        Stream.value(Uint8List.fromList(utf8.encode('{"v":1}'))),
        200,
        isRedirect: true,
        redirects: [
          RedirectRecord(
            302,
            'GET',
            Uri.parse('https://other.example.net/api/items?page=1'),
          ),
        ],
        headers: {
          'content-type': ['application/json'],
          'cache-control': ['public, max-age=3600'],
        },
      );
      final adapter = _FakeAdapter([redirecting, redirecting]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      final first = await cache.get(_url, gate: _gate());
      final second = await cache.get(_url, gate: _gate());

      expect(first.disposition, PublicHttpCacheDisposition.bypassed);
      expect(first.bypass, PublicHttpCacheBypass.redirected);
      expect(second.disposition, PublicHttpCacheDisposition.bypassed);
      expect(adapter.calls, 2);
    });

    test('hard entry age ceiling defeats max-stale touch extension', () async {
      // Jam injeksi mulai dari waktu nyata: responseDate entri
      // dicap paket dengan jam dinding, jadi tanggal tetap di
      // masa lalu membuat entri tampak dari masa depan (>1 jam)
      // dan ditolak guard begitu waktu nyata melewatinya.
      var now = DateTime.now().toUtc();
      final adapter = _FakeAdapter([
        _ok('{"v":1}', cacheControl: 'public, max-age=604800'),
        _ok('{"v":2}', cacheControl: 'public, max-age=604800'),
      ]);
      final cache = PublicHttpCache(adapter: adapter, clock: () => now);
      addTearDown(cache.dispose);

      await cache.get(_url, gate: _gate());
      now = now.add(const Duration(days: 6));
      final hit = await cache.get(_url, gate: _gate());
      expect(hit.fromCache, isTrue);
      now = now.add(const Duration(days: 2));
      final afterCeiling = await cache.get(_url, gate: _gate());

      expect(afterCeiling.disposition, PublicHttpCacheDisposition.network);
      expect(afterCeiling.data, {'v': 2});
      expect(adapter.calls, 2);
    });
  });

  group('PublicHttpCache gate and credential refusals', () {
    test('sensitive headers block before any network access', () async {
      for (final headers in [
        {'Authorization': 'Bearer secret'},
        {'Cookie': 'session=secret'},
        {'X-Api-Key': 'secret'},
        {'X-Custom-Token': 'secret'},
      ]) {
        final adapter = _FakeAdapter([]);
        final cache = PublicHttpCache(adapter: adapter);
        final result = await cache.get(_url, gate: _gate(), headers: headers);
        expect(result.disposition, PublicHttpCacheDisposition.blocked);
        expect(result.block, PublicHttpCacheBlock.sensitiveHeaders);
        expect(adapter.calls, 0);
        await cache.dispose();
      }
    });

    test('credential query keys block before any network access', () async {
      for (final query in [
        'api_key=secret',
        'access_token=secret',
        'x-amz-signature=secret',
        'session_id=secret',
        'code=secret',
      ]) {
        final adapter = _FakeAdapter([]);
        final cache = PublicHttpCache(adapter: adapter);
        final result = await cache.get(
          Uri.parse('https://catalog.example.com/api/items?$query'),
          gate: _gate(),
        );
        expect(result.block, PublicHttpCacheBlock.credentialUrl, reason: query);
        expect(adapter.calls, 0);
        await cache.dispose();
      }
    });

    test('non-public, fragment, and userinfo URLs block', () async {
      for (final raw in [
        'http://catalog.example.com/api/items',
        'https://127.0.0.1/api/items',
        'https://192.168.1.10/api/items',
        'https://catalog.example.com/api/items#frag',
        'https://user:pass@catalog.example.com/api/items',
        'https://localhost/api/items',
      ]) {
        final adapter = _FakeAdapter([]);
        final cache = PublicHttpCache(adapter: adapter);
        final result = await cache.get(Uri.parse(raw), gate: _gate());
        expect(result.block, PublicHttpCacheBlock.invalidUrl, reason: raw);
        expect(adapter.calls, 0);
        await cache.dispose();
      }
    });

    test('stream response type blocks', () async {
      final adapter = _FakeAdapter([]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      final result = await cache.get(
        _url,
        gate: _gate(),
        responseType: ResponseType.stream,
      );

      expect(result.block, PublicHttpCacheBlock.unsupportedResponseType);
      expect(adapter.calls, 0);
    });

    test('identity not loaded blocks and clears prior entries', () async {
      final adapter = _FakeAdapter([_ok('{"v":1}'), _ok('{"v":1}')]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      await cache.get(_url, gate: _gate());
      final blocked = await cache.get(
        _url,
        gate: _gate(identityLoaded: false),
      );
      final after = await cache.get(_url, gate: _gate());

      expect(blocked.block, PublicHttpCacheBlock.identityNotLoaded);
      expect(after.disposition, PublicHttpCacheDisposition.network);
      expect(adapter.calls, 2);
    });

    test('empty profile scope blocks as identity not loaded', () async {
      final adapter = _FakeAdapter([]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      final result = await cache.get(_url, gate: _gate(profileScope: '  '));

      expect(result.block, PublicHttpCacheBlock.identityNotLoaded);
      expect(adapter.calls, 0);
    });

    test('NSFW without toggle blocks; with toggle bypasses cache', () async {
      final adapter = _FakeAdapter([_ok('{"v":1}'), _ok('{"v":1}')]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      final blocked = await cache.get(_url, gate: _gate(), isNsfw: true);
      expect(blocked.block, PublicHttpCacheBlock.nsfwNeedsAdultToggle);
      expect(adapter.calls, 0);

      final adult = _gate(adultToggle18: true);
      final first = await cache.get(_url, gate: adult, isNsfw: true);
      final second = await cache.get(_url, gate: adult, isNsfw: true);
      expect(first.disposition, PublicHttpCacheDisposition.bypassed);
      expect(first.bypass, PublicHttpCacheBypass.nsfwMedia);
      expect(second.disposition, PublicHttpCacheDisposition.bypassed);
      expect(adapter.calls, 2);
    });

    test('disposed cache blocks without network access', () async {
      final adapter = _FakeAdapter([]);
      final cache = PublicHttpCache(adapter: adapter);
      await cache.dispose();

      final result = await cache.get(_url, gate: _gate());

      expect(result.block, PublicHttpCacheBlock.disposed);
      expect(adapter.calls, 0);
    });
  });

  group('PublicHttpCache bypass and partition discipline', () {
    test('Kids bypasses, is never served adult cache, flip clears', () async {
      final adapter = _FakeAdapter([
        _ok('{"v":"adult"}'),
        _ok('{"v":"kids"}'),
        _ok('{"v":"adult-again"}'),
      ]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      await cache.get(_url, gate: _gate());
      final kids = await cache.get(
        _url,
        gate: _gate(isKids: true, profileScope: 'profile-kids'),
      );
      final adultAgain = await cache.get(_url, gate: _gate());

      expect(kids.disposition, PublicHttpCacheDisposition.bypassed);
      expect(kids.bypass, PublicHttpCacheBypass.kidsProfile);
      expect(kids.data, {'v': 'kids'});
      expect(adultAgain.disposition, PublicHttpCacheDisposition.network);
      expect(adultAgain.data, {'v': 'adult-again'});
      expect(adapter.calls, 3);
    });

    test('incognito bypasses read and write', () async {
      final adapter = _FakeAdapter([
        _ok('{"v":"incognito"}'),
        _ok('{"v":"normal"}'),
      ]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      final incognito = await cache.get(_url, gate: _gate(isIncognito: true));
      final normal = await cache.get(_url, gate: _gate());
      final hit = await cache.get(_url, gate: _gate());

      expect(incognito.disposition, PublicHttpCacheDisposition.bypassed);
      expect(incognito.bypass, PublicHttpCacheBypass.incognito);
      expect(normal.disposition, PublicHttpCacheDisposition.network);
      expect(hit.fromCache, isTrue);
      expect(adapter.calls, 2);
    });

    test('profile flip never serves across accounts and clears', () async {
      final adapter = _FakeAdapter([
        _ok('{"v":"a"}'),
        _ok('{"v":"b"}'),
        _ok('{"v":"a2"}'),
      ]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      await cache.get(_url, gate: _gate(profileScope: 'account-a'));
      final other = await cache.get(
        _url,
        gate: _gate(profileScope: 'account-b'),
      );
      final back = await cache.get(_url, gate: _gate(profileScope: 'account-a'));

      expect(other.disposition, PublicHttpCacheDisposition.network);
      expect(other.data, {'v': 'b'});
      expect(back.disposition, PublicHttpCacheDisposition.network);
      expect(adapter.calls, 3);
    });

    test('search query bypasses and title never enters the key', () async {
      final adapter = _FakeAdapter([_ok('{"v":1}'), _ok('{"v":1}')]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);
      final searchUrl = Uri.parse(
        'https://catalog.example.com/api/search?q=SecretTitle',
      );

      final first = await cache.get(searchUrl, gate: _gate());
      final second = await cache.get(searchUrl, gate: _gate());

      expect(first.bypass, PublicHttpCacheBypass.searchQuery);
      expect(second.disposition, PublicHttpCacheDisposition.bypassed);
      expect(adapter.calls, 2);
      final key = PublicHttpCache.debugCacheKey(
        profileScope: 'profile-a',
        url: searchUrl,
      );
      expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(key.contains('SecretTitle'), isFalse);
      expect(first.logSummary.contains('SecretTitle'), isFalse);
      expect(first.logSummary.contains('catalog.example.com'), isFalse);
    });

    test('JWT-shaped and oversized query values bypass', () async {
      final adapter = _FakeAdapter([_ok('{"v":1}'), _ok('{"v":1}')]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      final jwt = await cache.get(
        Uri.parse(
          'https://catalog.example.com/api/items'
          '?cursor=aaaaaaaaaa.bbbbbbbbbb.cccccccccccc',
        ),
        gate: _gate(),
      );
      final long = await cache.get(
        Uri.parse(
          'https://catalog.example.com/api/items?cursor=${'x' * 200}',
        ),
        gate: _gate(),
      );

      expect(jwt.disposition, PublicHttpCacheDisposition.bypassed);
      expect(long.disposition, PublicHttpCacheDisposition.bypassed);
      expect(adapter.calls, 2);
    });

    test('non-allowlisted header is dropped and bypasses', () async {
      final adapter = _FakeAdapter([_ok('{"v":1}')]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      final result = await cache.get(
        _url,
        gate: _gate(),
        headers: const {'Referer': 'https://elsewhere.example/'},
      );

      expect(result.disposition, PublicHttpCacheDisposition.bypassed);
      expect(result.droppedHeaderCount, 1);
      expect(
        adapter.requests.single.headers.keys.map(
          (k) => k.toLowerCase(),
        ),
        isNot(contains('referer')),
      );
    });

    test('Accept-Language partitions entries', () async {
      final adapter = _FakeAdapter([_ok('{"v":"en"}'), _ok('{"v":"id"}')]);
      final cache = PublicHttpCache(adapter: adapter);
      addTearDown(cache.dispose);

      await cache.get(
        _url,
        gate: _gate(),
        headers: const {'Accept-Language': 'en'},
      );
      final indonesian = await cache.get(
        _url,
        gate: _gate(),
        headers: const {'Accept-Language': 'id'},
      );
      final englishHit = await cache.get(
        _url,
        gate: _gate(),
        headers: const {'Accept-Language': 'en'},
      );

      expect(indonesian.disposition, PublicHttpCacheDisposition.network);
      expect(englishHit.fromCache, isTrue);
      expect(englishHit.data, {'v': 'en'});
      expect(adapter.calls, 2);
    });
  });

  group('PublicHttpCache stale-on-error discipline', () {
    Future<PublicHttpCache> seeded(_FakeAdapter adapter) async {
      final cache = PublicHttpCache(adapter: adapter);
      await cache.get(_url, gate: _gate());
      return cache;
    }

    _Handler staleSeed() => _ok(
      '{"v":"stale"}',
      cacheControl: 'public, max-age=0',
      headers: {
        'etag': ['"abc"'],
      },
    );

    test('503 serves stale within max-stale', () async {
      final adapter = _FakeAdapter([
        staleSeed(),
        _ok('{"error":"down"}', status: 503),
      ]);
      final cache = await seeded(adapter);
      addTearDown(cache.dispose);

      final result = await cache.get(_url, gate: _gate());

      expect(result.fromCache, isTrue);
      expect(result.data, {'v': 'stale'});
      expect(adapter.calls, 2);
    });

    test('network failure serves stale within max-stale', () async {
      final adapter = _FakeAdapter([
        staleSeed(),
        (options) async => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      ]);
      final cache = await seeded(adapter);
      addTearDown(cache.dispose);

      final result = await cache.get(_url, gate: _gate());

      expect(result.fromCache, isTrue);
      expect(result.data, {'v': 'stale'});
    });

    test('401, 403, 404, and 429 never serve stale', () async {
      for (final status in [401, 403, 404, 429]) {
        final adapter = _FakeAdapter([
          staleSeed(),
          _ok('{"error":"no"}', status: status),
        ]);
        final cache = await seeded(adapter);
        await expectLater(
          cache.get(_url, gate: _gate()),
          throwsA(isA<DioException>()),
          reason: 'status $status',
        );
        await cache.dispose();
      }
    });

    test('allowStaleOnError false surfaces the 503', () async {
      final adapter = _FakeAdapter([
        staleSeed(),
        _ok('{"error":"down"}', status: 503),
      ]);
      final cache = await seeded(adapter);
      addTearDown(cache.dispose);

      await expectLater(
        cache.get(_url, gate: _gate(), allowStaleOnError: false),
        throwsA(isA<DioException>()),
      );
    });
  });

  group('PublicHttpCache key discipline', () {
    test('keys separate partition, query, and language; order-free', () {
      final base = PublicHttpCache.debugCacheKey(
        profileScope: 'profile-a',
        url: Uri.parse('https://catalog.example.com/api/items?page=1&sort=asc'),
      );
      final reordered = PublicHttpCache.debugCacheKey(
        profileScope: 'profile-a',
        url: Uri.parse('https://catalog.example.com/api/items?sort=asc&page=1'),
      );
      final otherProfile = PublicHttpCache.debugCacheKey(
        profileScope: 'profile-b',
        url: Uri.parse('https://catalog.example.com/api/items?page=1&sort=asc'),
      );
      final otherPage = PublicHttpCache.debugCacheKey(
        profileScope: 'profile-a',
        url: Uri.parse('https://catalog.example.com/api/items?page=2&sort=asc'),
      );
      final otherLanguage = PublicHttpCache.debugCacheKey(
        profileScope: 'profile-a',
        url: Uri.parse('https://catalog.example.com/api/items?page=1&sort=asc'),
        headers: const {'Accept-Language': 'id'},
      );

      expect(base, reordered);
      expect(base, isNot(otherProfile));
      expect(base, isNot(otherPage));
      expect(base, isNot(otherLanguage));
      expect(base, matches(RegExp(r'^[0-9a-f]{64}$')));
    });
  });
}
