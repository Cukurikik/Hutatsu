import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final now = DateTime.utc(2026, 12, 19, 5);
final fixtureHash = hutatsuPluginSha256Hex(
  utf8.encode('artefak-plugin-fixture'),
);

Map<String, dynamic> manifestJson({
  String id = 'contoh.player',
  bool nsfw = false,
}) {
  return {
    'schemaVersion': 1,
    'id': id,
    'name': 'Contoh Player',
    'version': '1.2.3',
    'kind': 'player',
    'capabilities': ['playbackProvide'],
    'entry': 'https://plugins.example.com/$id/entry.json',
    'artifact': 'https://cdn.example.com/$id.zip',
    'sha256': hutatsuPluginSha256Hex(
      utf8.encode('artefak-plugin-fixture-$id'),
    ),
    'entrySha256': hutatsuPluginSha256Hex(
      utf8.encode('entry-plugin-fixture-$id'),
    ),
    'nsfw': nsfw,
    'minAppVersion': '2.3.0',
  };
}

List<int> indexBytes(
  DateTime generatedAt, {
  List<Map<String, dynamic>>? plugins,
}) {
  return utf8.encode(jsonEncode({
    'schemaVersion': 1,
    'generatedAt': generatedAt.toUtc().toIso8601String(),
    'plugins': plugins ?? [manifestJson()],
  }));
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
  );
}

HutatsuPluginIndexHttpResponse response(
  int status, {
  List<int> body = const [],
  Map<String, String> headers = const {},
  Stream<List<int>>? stream,
}) {
  return HutatsuPluginIndexHttpResponse(
    statusCode: status,
    headers: headers,
    body: stream ?? Stream.value(body),
  );
}

final primary = Uri.parse(
  'https://hutatsu-assets.example.workers.dev'
  '/ext-index/plugins/index.json',
);
final mirror = Uri.parse(
  'https://mirror.example.net/ext-index/plugins/index.json',
);

void main() {
  group('konfigurasi produksi', () {
    test('origin dari PublicAssetResolver, cermin kosong', () {
      final config =
          HutatsuPluginIndexFetchConfig.production();
      expect(
        config.primaryUrl.toString(),
        'https://hutatsu-assets.njirlah.workers.dev'
        '/ext-index/plugins/index.json',
      );
      expect(config.mirrorUrls, isEmpty);
    });
  });

  group('gate fail-closed sebelum fetch', () {
    for (final blocked in [
      context(identityLoaded: false),
      context(isKids: true),
      context(isIncognito: true),
    ]) {
      test('konteks terblokir: nol transport', () async {
        var calls = 0;
        final fetcher = HutatsuPluginIndexFetcher(
          config: HutatsuPluginIndexFetchConfig(
            primaryUrl: primary,
          ),
          transport: (url, headers) async {
            calls++;
            return response(200, body: indexBytes(now));
          },
          now: () => now,
        );
        final result = await fetcher.fetch(blocked);
        expect(
          result.status,
          HutatsuPluginIndexFetchStatus.gateBlocked,
        );
        expect(result.index, isNull);
        expect(calls, 0);
      });
    }

    test('visiblePlugins menyaring nsfw + konteks', () async {
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async => response(
          200,
          body: indexBytes(now, plugins: [
            manifestJson(),
            manifestJson(id: 'contoh.dewasa', nsfw: true),
          ]),
        ),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.visiblePlugins(context()), hasLength(1));
      expect(
        result.visiblePlugins(context(adultToggle18: true)),
        hasLength(2),
      );
      expect(
        result.visiblePlugins(context(isKids: true)),
        isEmpty,
      );
      expect(
        result.visiblePlugins(context(isIncognito: true)),
        isEmpty,
      );
    });
  });

  group('rantai primary-mirror-cache-bawaan', () {
    test('primary sah: cache ditulis, sumber primary',
        () async {
      List<int>? written;
      String? writtenEtag;
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
          mirrorUrls: [mirror],
        ),
        transport: (url, headers) async => response(
          200,
          body: indexBytes(now),
          headers: {'etag': '"v2"'},
        ),
        cacheWrite: (bytes, etag) async {
          written = bytes;
          writtenEtag = etag;
        },
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.status, HutatsuPluginIndexFetchStatus.ok);
      expect(result.source, HutatsuPluginIndexSource.primary);
      expect(written, isNotNull);
      expect(writtenEtag, '"v2"');
    });

    test('primary mati, mirror sah dipakai', () async {
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
          mirrorUrls: [mirror],
        ),
        transport: (url, headers) async {
          if (url.host == primary.host) {
            throw StateError('mati');
          }
          return response(200, body: indexBytes(now));
        },
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.source, HutatsuPluginIndexSource.mirror);
    });

    test('jaringan mati: cache terakhir bagus disajikan',
        () async {
      final cached = indexBytes(
        now.subtract(const Duration(days: 1)),
      );
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async =>
            throw StateError('offline'),
        cacheRead: () async => (bytes: cached, etag: '"v1"'),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.status, HutatsuPluginIndexFetchStatus.ok);
      expect(result.source, HutatsuPluginIndexSource.cache);
      expect(result.retryAt, isNotNull);
    });

    test('cache rusak + jaringan mati: bawaan dipakai',
        () async {
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async => response(503),
        cacheRead: () async =>
            (bytes: utf8.encode('bukan json'), etag: null),
        bundledRead: () async => indexBytes(
          now.subtract(const Duration(days: 2)),
        ),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.source, HutatsuPluginIndexSource.bundled);
    });

    test('bawaan lebih baru dari cache menang saat offline',
        () async {
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async =>
            throw StateError('offline'),
        cacheRead: () async => (
          bytes: indexBytes(
            now.subtract(const Duration(days: 5)),
          ),
          etag: null,
        ),
        bundledRead: () async => indexBytes(
          now.subtract(const Duration(days: 1)),
        ),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.source, HutatsuPluginIndexSource.bundled);
    });

    test('semua gagal: status jujur + retryAt backoff',
        () async {
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async =>
            throw StateError('offline'),
        cacheRead: () async =>
            (bytes: utf8.encode('rusak'), etag: null),
        now: () => now,
      );
      final result = await fetcher.fetch(context(), attempt: 2);
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.networkFailed,
      );
      expect(result.index, isNull);
      expect(
        result.retryAt,
        now.add(const Duration(minutes: 4)),
      );
    });

    test('tanpa origin/cache/bawaan: notConfigured', () async {
      final fetcher = HutatsuPluginIndexFetcher(
        config: const HutatsuPluginIndexFetchConfig(),
        transport: (url, headers) async =>
            throw StateError('tidak boleh dipanggil'),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.notConfigured,
      );
    });
  });

  group('anti-rollback + cache tidak ditimpa kandidat buruk',
      () {
    test('index jaringan lebih tua ditolak, cache disajikan',
        () async {
      var writes = 0;
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async => response(
          200,
          body: indexBytes(
            now.subtract(const Duration(days: 3)),
          ),
        ),
        cacheRead: () async => (
          bytes: indexBytes(
            now.subtract(const Duration(days: 1)),
          ),
          etag: null,
        ),
        cacheWrite: (bytes, etag) async => writes++,
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.source, HutatsuPluginIndexSource.cache);
      expect(writes, 0);
    });

    test('segenerasi beda isi ditolak sebagai rollback',
        () async {
      final generated = now.subtract(const Duration(days: 1));
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async => response(
          200,
          body: indexBytes(generated, plugins: [
            manifestJson(id: 'contoh.lain'),
          ]),
        ),
        cacheRead: () async =>
            (bytes: indexBytes(generated), etag: null),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.source, HutatsuPluginIndexSource.cache);
      expect(result.index!.plugins.single.id, 'contoh.player');
    });

    test('body rusak tidak menimpa cache', () async {
      var writes = 0;
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async =>
            response(200, body: utf8.encode('{"rusak"')),
        cacheRead: () async => (
          bytes: indexBytes(
            now.subtract(const Duration(days: 1)),
          ),
          etag: null,
        ),
        cacheWrite: (bytes, etag) async => writes++,
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.source, HutatsuPluginIndexSource.cache);
      expect(writes, 0);
    });

    test('304 menyajikan cache + kirim If-None-Match',
        () async {
      Map<String, String>? sent;
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async {
          sent = headers;
          return response(304);
        },
        cacheRead: () async => (
          bytes: indexBytes(
            now.subtract(const Duration(days: 1)),
          ),
          etag: '"v1"',
        ),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.source, HutatsuPluginIndexSource.cache);
      expect(sent?['if-none-match'], '"v1"');
    });

    test('ETag cache rusak tidak masuk header', () async {
      Map<String, String>? sent;
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async {
          sent = headers;
          return response(200, body: indexBytes(now));
        },
        cacheRead: () async => (
          bytes: indexBytes(
            now.subtract(const Duration(days: 1)),
          ),
          etag: 'x\r\ninjected: 1',
        ),
        now: () => now,
      );
      await fetcher.fetch(context());
      expect(sent?.containsKey('if-none-match'), isFalse);
    });
  });

  group('cap aliran 2 MiB + verifier seam', () {
    test('aliran melebihi cap dibatalkan, invalidIndex',
        () async {
      var cancelled = false;
      final controller = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async {
          scheduleMicrotask(() {
            controller.add(List.filled(1024 * 1024, 65));
            controller.add(List.filled(1024 * 1024, 65));
            controller.add(List.filled(1024, 65));
          });
          return response(200, stream: controller.stream);
        },
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.invalidIndex,
      );
      expect(cancelled, isTrue);
      await controller.close();
    });

    test('content-length raksasa ditolak tanpa baca body',
        () async {
      var listened = false;
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async => response(
          200,
          headers: {'content-length': '999999999'},
          stream: Stream.fromIterable([utf8.encode('x')])
              .map((chunk) {
            listened = true;
            return chunk;
          }),
        ),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.invalidIndex,
      );
      expect(listened, isFalse);
    });

    test('verifier menolak: kandidat tidak dipercaya',
        () async {
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async =>
            response(200, body: indexBytes(now)),
        verifier: (bytes) => false,
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.invalidIndex,
      );
    });

    test('verifier melempar: fail-closed, bukan crash',
        () async {
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async =>
            response(200, body: indexBytes(now)),
        verifier: (bytes) => throw StateError('pin rusak'),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.index, isNull);
    });
  });

  group('429 + Retry-After + backoff', () {
    test('429 berhenti: cermin tidak dihantam', () async {
      final hosts = <String>[];
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
          mirrorUrls: [mirror],
        ),
        transport: (url, headers) async {
          hosts.add(url.host);
          return response(
            429,
            headers: {'retry-after': '3600'},
          );
        },
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.rateLimited,
      );
      expect(result.retryAt, now.add(const Duration(hours: 1)));
      expect(hosts, [primary.host]);
    });

    test('429 dengan cache: cache + retryAt tetap jujur',
        () async {
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async => response(
          429,
          headers: {'retry-after': '120'},
        ),
        cacheRead: () async => (
          bytes: indexBytes(
            now.subtract(const Duration(days: 1)),
          ),
          etag: null,
        ),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.status, HutatsuPluginIndexFetchStatus.ok);
      expect(result.source, HutatsuPluginIndexSource.cache);
      expect(
        result.retryAt,
        now.add(const Duration(minutes: 2)),
      );
    });

    test('Retry-After HTTP-date + cap 7 hari', () {
      expect(
        hutatsuPluginIndexFetchRetryAfter(
          'Sat, 19 Dec 2026 06:00:00 GMT',
          now,
        ),
        const Duration(hours: 1),
      );
      expect(
        hutatsuPluginIndexFetchRetryAfter('999999999', now),
        const Duration(days: 7),
      );
      expect(
        hutatsuPluginIndexFetchRetryAfter('kemarin', now),
        isNull,
      );
      expect(
        hutatsuPluginIndexFetchRetryAfter(
          'Mon, 31 Feb 2026 06:00:00 GMT',
          now,
        ),
        isNull,
      );
    });

    test('Retry-After masa lalu lantai 1 menit', () {
      expect(
        hutatsuPluginIndexFetchRetryAfter('-30', now),
        const Duration(minutes: 1),
      );
      expect(
        hutatsuPluginIndexFetchRetryAfter(
          'Sat, 19 Dec 2026 04:00:00 GMT',
          now,
        ),
        const Duration(minutes: 1),
      );
    });

    test('backoff berlipat cap 6 jam', () {
      expect(
        hutatsuPluginIndexFetchBackoff(0),
        const Duration(minutes: 1),
      );
      expect(
        hutatsuPluginIndexFetchBackoff(3),
        const Duration(minutes: 8),
      );
      expect(
        hutatsuPluginIndexFetchBackoff(99),
        const Duration(hours: 6),
      );
    });
  });

  group('konkurensi + deadline aliran', () {
    test('fetch konkuren berbagi satu transport', () async {
      var calls = 0;
      final gate = Completer<void>();
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: (url, headers) async {
          calls++;
          await gate.future;
          return response(200, body: indexBytes(now));
        },
        now: () => now,
      );
      final first = fetcher.fetch(context());
      final second = fetcher.fetch(context());
      gate.complete();
      final results = await Future.wait([first, second]);
      expect(calls, 1);
      expect(results[0].isOk, isTrue);
      expect(results[1].isOk, isTrue);
      // Sesudah selesai, fetch berikutnya jalan lagi.
      await fetcher.fetch(context());
      expect(calls, 2);
    });

    test('slow-drip melewati deadline total ditolak',
        () async {
      Stream<List<int>> drip() async* {
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(
            const Duration(milliseconds: 30),
          );
          yield [65];
        }
      }

      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
          timeout: const Duration(milliseconds: 100),
        ),
        transport: (url, headers) async =>
            response(200, stream: drip()),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.index, isNull);
    });
  });

  group('origin fail-closed', () {
    test('blacklist/http/query/host duplikat dibuang',
        () async {
      final hosts = <String>[];
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: Uri.parse(
            'https://animeindo.cloud/ext-index/index.json',
          ),
          mirrorUrls: [
            Uri.parse('http://mirror.example.net/index.json'),
            Uri.parse(
              'https://mirror.example.net/index.json?token=x',
            ),
            mirror,
            Uri.parse(
              'https://mirror.example.net/lain/index.json',
            ),
            Uri.parse('https://sub.myanimeku.com/index.json'),
          ],
        ),
        transport: (url, headers) async {
          hosts.add(url.host);
          return response(200, body: indexBytes(now));
        },
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.source, HutatsuPluginIndexSource.mirror);
      expect(hosts, ['mirror.example.net']);
    });
  });

  group('transport HTTP produksi', () {
    test('redirect tidak diikuti, 3xx jadi kegagalan',
        () async {
      var sawRedirectFlag = true;
      final client = MockClient((request) async {
        sawRedirectFlag = request.followRedirects;
        return http.Response('', 302, headers: {
          'location': 'https://animeindo.cloud/index.json',
        });
      });
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: hutatsuPluginIndexHttpTransport(client),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(sawRedirectFlag, isFalse);
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.networkFailed,
      );
    });

    test('200 lewat MockClient terparse end-to-end',
        () async {
      final client = MockClient((request) async {
        return http.Response.bytes(
          indexBytes(now),
          200,
          headers: {'etag': '"v9"'},
        );
      });
      final fetcher = HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(
          primaryUrl: primary,
        ),
        transport: hutatsuPluginIndexHttpTransport(client),
        now: () => now,
      );
      final result = await fetcher.fetch(context());
      expect(result.status, HutatsuPluginIndexFetchStatus.ok);
      expect(result.index!.plugins, hasLength(1));
    });
  });
}
