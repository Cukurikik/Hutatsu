import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/cache/index_cache.dart';
import 'package:hutatsu/core/time/clock.dart';

/// Ronde 55: the shared persistent index cache. Every case drives
/// a FakeClock and a scripted fetcher — no network, no real
/// timers, no sleeping.
class _FakeFetcher {
  _FakeFetcher(this._handler);

  final Future<IndexFetchResponse> Function(
    Uri url,
    Map<String, String> headers,
    int call,
  )
  _handler;

  final List<({Uri url, Map<String, String> headers})> requests = [];
  var _calls = 0;

  Future<IndexFetchResponse> call(Uri url, Map<String, String> headers) {
    requests.add((url: url, headers: Map.of(headers)));
    return _handler(url, headers, _calls++);
  }
}

IndexFetchResponse _ok(
  String body, {
  String? etag,
  String? lastModified,
  Uri? finalUrl,
}) => IndexFetchResponse(
  status: 200,
  bytes: utf8.encode(body),
  headers: {'etag': ?etag, 'last-modified': ?lastModified},
  finalUrl: finalUrl,
);

class _ThrowingAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      message: 'failed: ${options.uri}',
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;
  late FakeClock clock;
  var boxSeq = 0;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('index_cache_test');
    Hive.init(dir.path);
    clock = FakeClock(DateTime.utc(2026, 12, 14, 6));
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<IndexCache> makeCache(
    _FakeFetcher fetcher, {
    int maxEntries = IndexCache.defaultMaxEntries,
  }) async {
    final name = 'index_cache_test_${boxSeq++}';
    await Hive.openBox<dynamic>(name);
    return IndexCache(clock: clock, fetcher: fetcher.call, boxName: name, maxEntries: maxEntries);
  }

  final url = Uri.parse('https://example.com/repo/index.json');
  const ttl = Duration(hours: 6);

  group('TTL freshness (T1/T2/T3/T6/T8/T9)', () {
    test('fresh inside TTL makes zero requests; exactly at TTL is stale',
        () async {
      final fetcher = _FakeFetcher(
        (u, h, call) async => _ok('["v$call"]', etag: '"v$call"'),
      );
      final cache = await makeCache(fetcher);

      final first = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(first.freshness, IndexCacheFreshness.fetched);
      expect(fetcher.requests, hasLength(1));

      clock.advance(ttl - const Duration(seconds: 1));
      final fresh = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(fresh.freshness, IndexCacheFreshness.fresh);
      expect(fresh.text, '["v0"]');
      expect(fetcher.requests, hasLength(1), reason: 'T1: zero requests');

      clock.advance(const Duration(seconds: 1)); // exactly at TTL
      final atBoundary = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(
        atBoundary.freshness,
        IndexCacheFreshness.fetched,
        reason: 'T2: boundary is exclusive, a refresh must run',
      );
      expect(fetcher.requests, hasLength(2));

      // T6: TTL restarts from the successful refresh.
      clock.advance(ttl - const Duration(seconds: 1));
      final stillFresh = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(stillFresh.freshness, IndexCacheFreshness.fresh);
      expect(fetcher.requests, hasLength(2));
    });

    test('only the stale repo is fetched (T3)', () async {
      final fetcher = _FakeFetcher((u, h, call) async => _ok('["$u"]'));
      final cache = await makeCache(fetcher);
      final other = Uri.parse('https://example.com/other/index.json');
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      clock.advance(const Duration(hours: 3));
      await cache.getOrFetch(ecosystem: 'test', url: other, ttl: ttl);
      clock.advance(const Duration(hours: 3, seconds: 1));
      fetcher.requests.clear();
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      await cache.getOrFetch(ecosystem: 'test', url: other, ttl: ttl);
      expect(fetcher.requests.map((r) => r.url), [url]);
    });

    test('fetchedAt in the future is stale, not fresh forever (T8)',
        () async {
      final fetcher = _FakeFetcher(
        (u, h, call) async => _ok('["v$call"]'),
      );
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      clock.advance(const Duration(hours: -2)); // device clock moved back
      final result = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(result.freshness, IndexCacheFreshness.fetched);
      expect(fetcher.requests, hasLength(2));
    });

    test('cache survives restart: new instance, zero requests (T9)',
        () async {
      final fetcher = _FakeFetcher((u, h, call) async => _ok('["v1"]'));
      final name = 'index_cache_test_${boxSeq++}';
      await Hive.openBox<dynamic>(name);
      final first = IndexCache(
        clock: clock,
        fetcher: fetcher.call,
        boxName: name,
      );
      await first.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      await Hive.box<dynamic>(name).close();
      await Hive.openBox<dynamic>(name);
      final restarted = IndexCache(
        clock: clock,
        fetcher: fetcher.call,
        boxName: name,
      );
      final result = await restarted.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(result.freshness, IndexCacheFreshness.fresh);
      expect(result.text, '["v1"]');
      expect(fetcher.requests, hasLength(1));
    });

    test('corrupt stored entry is dropped and re-fetched (T10)', () async {
      final fetcher = _FakeFetcher((u, h, call) async => _ok('["v1"]'));
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      // Corrupt every stored entry in place.
      final box = Hive.box<dynamic>(
        Hive.box<dynamic>('index_cache_test_${boxSeq - 1}').name,
      );
      for (final key in box.keys.toList()) {
        await box.put(key, {'v': 99, 'body': 'not-base64!!'});
      }
      final result = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(result.text, '["v1"]');
      expect(fetcher.requests, hasLength(2));
    });
  });

  group('ETag / 304 / validators (E1-E7)', () {
    test('ETag is sent back verbatim and 304 restarts TTL (E1/E2)',
        () async {
      var validations = 0;
      final fetcher = _FakeFetcher((u, h, call) async {
        if (call == 0) return _ok('["v1"]', etag: '"v1"');
        return const IndexFetchResponse(status: 304, bytes: []);
      });
      final cache = await makeCache(fetcher);
      bool validate(List<int> bytes) {
        validations++;
        return true;
      }

      await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
        validate: validate,
      );
      clock.advance(ttl + const Duration(minutes: 1));
      final revalidated = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
        validate: validate,
      );
      expect(fetcher.requests[1].headers['If-None-Match'], '"v1"');
      expect(revalidated.freshness, IndexCacheFreshness.revalidated);
      expect(revalidated.text, '["v1"]');
      expect(validations, 1, reason: 'E2: 304 body is not re-validated');

      clock.advance(ttl - const Duration(seconds: 1));
      final fresh = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(fresh.freshness, IndexCacheFreshness.fresh);
      expect(fetcher.requests, hasLength(2), reason: 'TTL restarted at 304');
    });

    test('304 with no cached body retries unconditional (E3)', () async {
      final fetcher = _FakeFetcher((u, h, call) async {
        if (call == 0) {
          return const IndexFetchResponse(status: 304, bytes: []);
        }
        return _ok('["v1"]');
      });
      final cache = await makeCache(fetcher);
      final result = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(result.text, '["v1"]');
      expect(fetcher.requests, hasLength(2));
      expect(fetcher.requests[1].headers, isEmpty);
    });

    test('weak ETag and Last-Modified round-trip verbatim (E4)', () async {
      final fetcher = _FakeFetcher((u, h, call) async {
        if (call == 0) {
          return _ok(
            '["v1"]',
            etag: 'W/"v1"',
            lastModified: 'Wed, 21 Oct 2015 07:28:00 GMT',
          );
        }
        return const IndexFetchResponse(status: 304, bytes: []);
      });
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      clock.advance(ttl + const Duration(minutes: 1));
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      expect(fetcher.requests[1].headers['If-None-Match'], 'W/"v1"');
      expect(
        fetcher.requests[1].headers['If-Modified-Since'],
        'Wed, 21 Oct 2015 07:28:00 GMT',
      );
    });

    test('validator of mirror A is never sent to mirror B (E5)', () async {
      final mirror = Uri.parse('https://mirror.example/repo/index.json');
      final fetcher = _FakeFetcher(
        (u, h, call) async => _ok('["v1"]', etag: '"from-${u.host}"'),
      );
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      await cache.getOrFetch(ecosystem: 'test', url: mirror, ttl: ttl);
      expect(fetcher.requests[1].headers, isEmpty);
      clock.advance(ttl + const Duration(minutes: 1));
      await cache.getOrFetch(ecosystem: 'test', url: mirror, ttl: ttl);
      expect(
        fetcher.requests[2].headers['If-None-Match'],
        '"from-mirror.example"',
      );
    });

    test('200 with identical body updates time, body wins (E6/E7)',
        () async {
      final fetcher = _FakeFetcher((u, h, call) async {
        return _ok(call == 0 ? '["v1"]' : '["v2"]', etag: '"same"');
      });
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      clock.advance(ttl + const Duration(minutes: 1));
      final result = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(result.text, '["v2"]', reason: 'E7: body beats a lying ETag');
      clock.advance(ttl - const Duration(seconds: 1));
      final fresh = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(fresh.freshness, IndexCacheFreshness.fresh);
    });

    test('validator is not stored across a redirect (E8)', () async {
      final elsewhere = Uri.parse('https://cdn.example/index.json');
      final fetcher = _FakeFetcher(
        (u, h, call) async => _ok('["v1"]', etag: '"v1"', finalUrl: elsewhere),
      );
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      clock.advance(ttl + const Duration(minutes: 1));
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      expect(fetcher.requests[1].headers, isEmpty);
    });
  });

  group('offline and broken indexes (O1-O5, T7)', () {
    test('offline serves the stale body, never empty (O1)', () async {
      var online = true;
      final fetcher = _FakeFetcher((u, h, call) async {
        if (!online) throw const SocketException('offline');
        return _ok('["v1"]');
      });
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      online = false;
      clock.advance(ttl + const Duration(hours: 2));
      final result = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(result.freshness, IndexCacheFreshness.stale);
      expect(result.text, '["v1"]');
    });

    test('no cache + offline throws honestly, negative-cached (O2/T7)',
        () async {
      final fetcher = _FakeFetcher(
        (u, h, call) async => throw const SocketException('offline'),
      );
      final cache = await makeCache(fetcher);
      await expectLater(
        cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl),
        throwsA(isA<SocketException>()),
      );
      clock.advance(const Duration(minutes: 30));
      await expectLater(
        cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl),
        throwsA(isA<IndexCacheException>()),
      );
      expect(fetcher.requests, hasLength(1), reason: 'negative TTL holds');
      clock.advance(const Duration(minutes: 31));
      await expectLater(
        cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl),
        throwsA(isA<SocketException>()),
      );
      expect(fetcher.requests, hasLength(2), reason: 'retries after 1h');
    });

    test('broken/empty 200 never overwrites a good body (O3/O4)', () async {
      final bodies = ['["v1"]', '<html>login</html>', '[]'];
      final fetcher = _FakeFetcher(
        (u, h, call) async => _ok(bodies[call.clamp(0, 2)]),
      );
      final cache = await makeCache(fetcher);
      bool validate(List<int> bytes) {
        final decoded = jsonDecode(utf8.decode(bytes));
        return decoded is List && decoded.isNotEmpty;
      }

      await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
        validate: validate,
      );
      clock.advance(ttl + const Duration(minutes: 1));
      final broken = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
        validate: validate,
      );
      expect(broken.freshness, IndexCacheFreshness.stale);
      expect(broken.text, '["v1"]');
      // Negative TTL: an immediate reopen does not re-hammer.
      final again = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
        validate: validate,
      );
      expect(again.text, '["v1"]');
      expect(fetcher.requests, hasLength(2));
      clock.advance(const Duration(hours: 1, seconds: 1));
      final empty = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
        validate: validate,
      );
      expect(empty.freshness, IndexCacheFreshness.stale);
      expect(empty.text, '["v1"]', reason: 'O4: empty is not a generation');
    });

    test('404/403/5xx keep the good body; 404 is reported (O5)', () async {
      final statuses = [200, 404, 403, 503];
      final fetcher = _FakeFetcher((u, h, call) async {
        final status = statuses[call.clamp(0, 3)];
        return status == 200
            ? _ok('["v1"]')
            : IndexFetchResponse(status: status, bytes: const []);
      });
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      for (final expected in [404, 403, 503]) {
        clock.advance(ttl + const Duration(hours: 2));
        final result = await cache.getOrFetch(
          ecosystem: 'test',
          url: url,
          ttl: ttl,
          force: true,
        );
        expect(result.freshness, IndexCacheFreshness.stale);
        expect(result.text, '["v1"]');
        expect(result.errorStatus, expected);
      }
    });

    test('oversize body is refused and keeps the good body (O5)', () async {
      final fetcher = _FakeFetcher((u, h, call) async {
        return _ok(call == 0 ? '["v1"]' : '["${'x' * 4096}"]');
      });
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
        maxBodyBytes: 1024,
      );
      clock.advance(ttl + const Duration(minutes: 1));
      final result = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
        maxBodyBytes: 1024,
      );
      expect(result.freshness, IndexCacheFreshness.stale);
      expect(result.text, '["v1"]');
    });

    test('force bypasses TTL and negative cache', () async {
      var online = true;
      final fetcher = _FakeFetcher((u, h, call) async {
        if (!online) throw const SocketException('offline');
        return _ok('["v$call"]');
      });
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      final forced = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
        force: true,
      );
      expect(forced.freshness, IndexCacheFreshness.fetched);
      online = false;
      clock.advance(ttl + const Duration(minutes: 1));
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      final calls = fetcher.requests.length;
      final forcedOffline = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
        force: true,
      );
      expect(forcedOffline.freshness, IndexCacheFreshness.stale);
      expect(fetcher.requests.length, calls + 1);
    });
  });

  group('429 / concurrency / single-flight (B1-B6)', () {
    test('429 cools the whole host, other hosts continue (B1)', () async {
      final sameHost = Uri.parse('https://example.com/other/index.json');
      final otherHost = Uri.parse('https://other.example/index.json');
      final fetcher = _FakeFetcher((u, h, call) async {
        if (u.host == 'example.com' && call == 0) {
          return const IndexFetchResponse(
            status: 429,
            bytes: [],
            headers: {'retry-after': '3600'},
          );
        }
        return _ok('["ok"]');
      });
      final cache = await makeCache(fetcher);
      await expectLater(
        cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl),
        throwsA(
          isA<IndexCacheException>().having((e) => e.status, 'status', 429),
        ),
      );
      await expectLater(
        cache.getOrFetch(ecosystem: 'test', url: sameHost, ttl: ttl),
        throwsA(isA<IndexCacheException>()),
      );
      expect(
        fetcher.requests.where((r) => r.url.host == 'example.com'),
        hasLength(1),
        reason: 'cooldown is per host, not per repo',
      );
      final other = await cache.getOrFetch(
        ecosystem: 'test',
        url: otherHost,
        ttl: ttl,
      );
      expect(other.text, '["ok"]');
      // Even a manual force respects the cooldown (B7 decision).
      await expectLater(
        cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl, force: true),
        throwsA(isA<IndexCacheException>()),
      );
      clock.advance(const Duration(minutes: 61));
      final after = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(after.text, '["ok"]');
    });

    test('Retry-After date honoured, huge values capped at 24h (B2)',
        () async {
      final cache = await makeCache(
        _FakeFetcher((u, h, call) async => _ok('[]')),
      );
      expect(
        cache.parseRetryAfter('3600'),
        const Duration(hours: 1),
      );
      // Clock is 2026-12-14 06:00 UTC; +2h as an HTTP-date.
      expect(
        cache.parseRetryAfter('Mon, 14 Dec 2026 08:00:00 GMT'),
        const Duration(hours: 2),
      );
      await cache.recordHostRateLimited(
        'example.com',
        retryAfter: const Duration(seconds: 999999),
      );
      final until = cache.hostCooldownUntil('example.com')!;
      expect(
        until.difference(clock.now()),
        const Duration(hours: 24),
      );
    });

    test('429 without Retry-After cools for one hour (B3)', () async {
      final fetcher = _FakeFetcher((u, h, call) async {
        if (call == 0) {
          return const IndexFetchResponse(status: 429, bytes: []);
        }
        return _ok('["ok"]');
      });
      final cache = await makeCache(fetcher);
      await expectLater(
        cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl),
        throwsA(isA<IndexCacheException>()),
      );
      clock.advance(const Duration(minutes: 59));
      await expectLater(
        cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl),
        throwsA(isA<IndexCacheException>()),
      );
      expect(fetcher.requests, hasLength(1));
      clock.advance(const Duration(minutes: 2));
      final after = await cache.getOrFetch(
        ecosystem: 'test',
        url: url,
        ttl: ttl,
      );
      expect(after.text, '["ok"]');
    });

    test('global cap 3, per-host serial, across ecosystems (B4/B8)',
        () async {
      var running = 0;
      var watermark = 0;
      final hostRunning = <String, int>{};
      var hostWatermark = 0;
      final gate = Completer<void>();
      final fetcher = _FakeFetcher((u, h, call) async {
        running++;
        watermark = watermark < running ? running : watermark;
        final hostCount = (hostRunning[u.host] ?? 0) + 1;
        hostRunning[u.host] = hostCount;
        hostWatermark =
            hostWatermark < hostCount ? hostCount : hostWatermark;
        await gate.future;
        running--;
        hostRunning[u.host] = hostCount - 1;
        return _ok('["ok"]');
      });
      final cache = await makeCache(fetcher);
      final futures = <Future<IndexCacheResult>>[
        for (var i = 0; i < 8; i++)
          cache.getOrFetch(
            ecosystem: i.isEven ? 'eco-a' : 'eco-b',
            url: Uri.parse('https://shared.example/repo$i/index.json'),
            ttl: ttl,
          ),
        for (var i = 0; i < 6; i++)
          cache.getOrFetch(
            ecosystem: 'eco-a',
            url: Uri.parse('https://host$i.example/index.json'),
            ttl: ttl,
          ),
      ];
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(watermark, lessThanOrEqualTo(3));
      expect(hostWatermark, 1, reason: 'one host never sees a burst');
      gate.complete();
      final results = await Future.wait(futures);
      expect(results, hasLength(14));
      expect(watermark, lessThanOrEqualTo(3));
    });

    test('concurrent callers share one fetch (B5)', () async {
      final gate = Completer<void>();
      final fetcher = _FakeFetcher((u, h, call) async {
        await gate.future;
        return _ok('["v1"]');
      });
      final cache = await makeCache(fetcher);
      final a = cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      final b = cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      gate.complete();
      final results = await Future.wait([a, b]);
      expect(results[0].text, '["v1"]');
      expect(results[1].text, '["v1"]');
      expect(fetcher.requests, hasLength(1));
    });

    test('a failing fetch is one attempt, no retry loop (B6)', () async {
      final fetcher = _FakeFetcher(
        (u, h, call) async =>
            const IndexFetchResponse(status: 503, bytes: []),
      );
      final cache = await makeCache(fetcher);
      await expectLater(
        cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl),
        throwsA(isA<IndexCacheException>()),
      );
      expect(fetcher.requests, hasLength(1));
    });
  });

  group('privacy and capacity (S1/S3)', () {
    test('token URL never lands in the stored box (S1)', () async {
      const marker = 'TOKENPENANDA1234567890';
      final tokenUrl = Uri.parse(
        'https://addon.example/$marker/manifest.json?key=$marker',
      );
      final fetcher = _FakeFetcher(
        (u, h, call) async => _ok('{"id":"addon"}', etag: '"v1"'),
      );
      final name = 'index_cache_test_${boxSeq++}';
      await Hive.openBox<dynamic>(name);
      final cache = IndexCache(
        clock: clock,
        fetcher: fetcher.call,
        boxName: name,
      );
      await cache.getOrFetch(
        ecosystem: 'stremio',
        url: tokenUrl,
        ttl: IndexCacheTtl.stremioManifest,
      );
      final box = Hive.box<dynamic>(name);
      final dump = [
        for (final key in box.keys) '$key=${box.get(key)}',
      ].join('\n');
      expect(dump.contains(marker), isFalse);
      expect(dump.contains('addon.example'), isFalse);
    });

    test('same host, different tokens stay separate (S3)', () async {
      final a = Uri.parse('https://addon.example/aaa/manifest.json');
      final b = Uri.parse('https://addon.example/bbb/manifest.json');
      final fetcher = _FakeFetcher(
        (u, h, call) async => _ok('{"id":"${u.pathSegments.first}"}'),
      );
      final cache = await makeCache(fetcher);
      final ra = await cache.getOrFetch(ecosystem: 'stremio', url: a, ttl: ttl);
      final rb = await cache.getOrFetch(ecosystem: 'stremio', url: b, ttl: ttl);
      expect(ra.text, contains('aaa'));
      expect(rb.text, contains('bbb'));
      final raAgain = await cache.getOrFetch(
        ecosystem: 'stremio',
        url: a,
        ttl: ttl,
      );
      expect(raAgain.text, contains('aaa'));
      expect(fetcher.requests, hasLength(2));
    });

    test('capacity evicts the oldest entry', () async {
      final fetcher = _FakeFetcher(
        (u, h, call) async => _ok('["${u.path}"]'),
      );
      final cache = await makeCache(fetcher, maxEntries: 2);
      for (var i = 0; i < 3; i++) {
        await cache.getOrFetch(
          ecosystem: 'test',
          url: Uri.parse('https://example.com/r$i/index.json'),
          ttl: ttl,
        );
        clock.advance(const Duration(minutes: 1));
      }
      fetcher.requests.clear();
      // r0 was evicted: fetching it again hits the network even
      // though it would still be inside its TTL.
      await cache.getOrFetch(
        ecosystem: 'test',
        url: Uri.parse('https://example.com/r0/index.json'),
        ttl: ttl,
      );
      expect(fetcher.requests, hasLength(1));
    });
  });
  group('transport error hygiene (LOW-5)', () {
    test('Dio failure surfaces without the repo URL/token', () async {
      final fetcher = dioIndexFetcher(
        dio: Dio()..httpClientAdapter = _ThrowingAdapter(),
      );
      Object? error;
      try {
        await fetcher(
          Uri.parse('https://example.com/SECRET-TOKEN-123/manifest.json'),
          const {},
        );
      } catch (e) {
        error = e;
      }
      expect(error, isA<IndexCacheException>());
      expect(error.toString(), isNot(contains('SECRET-TOKEN-123')));
      expect(error.toString(), isNot(contains('example.com')));
    });
  });
  group('profile purge', () {
    test('purgeAll drops bodies/cooldowns, keeps meta, refetches',
        () async {
      final fetcher = _FakeFetcher(
        (u, h, call) async => _ok('["v$call"]', etag: '"v$call"'),
      );
      final cache = await makeCache(fetcher);
      await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      await cache.putMeta('dex-deferred', {'seen': ['x']});
      await cache.recordHostRateLimited('example.com');
      expect(cache.peekFetchedAt('test', url), isNotNull);
      expect(cache.hostCooldownUntil('example.com'), isNotNull);

      await cache.purgeAll();

      expect(cache.peekFetchedAt('test', url), isNull);
      expect(cache.hostCooldownUntil('example.com'), isNull);
      expect(cache.getMeta('dex-deferred'), isNotNull);
      final again =
          await cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      expect(again.freshness, IndexCacheFreshness.fetched);
      expect(fetcher.requests, hasLength(2));
    });

    test('fetch in flight across purge neither serves nor stores',
        () async {
      final hold = Completer<IndexFetchResponse>();
      final fetcher = _FakeFetcher((u, h, call) => hold.future);
      final cache = await makeCache(fetcher);
      final pending =
          cache.getOrFetch(ecosystem: 'test', url: url, ttl: ttl);
      await Future<void>.delayed(Duration.zero);
      await cache.purgeAll();
      hold.complete(_ok('["adult"]'));
      await expectLater(pending, throwsA(isA<IndexCacheException>()));
      expect(cache.peekFetchedAt('test', url), isNull);
    });
  });
}
