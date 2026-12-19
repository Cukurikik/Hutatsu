import 'dart:convert';
import 'dart:io';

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

final primary = Uri.parse(
  'https://hutatsu-assets.example.workers.dev'
  '/ext-index/plugins/index.json',
);

void main() {
  late Directory root;
  late Directory cacheDir;
  late HutatsuPluginIndexDeviceCache cache;

  File cacheFile() => File(
        '${cacheDir.path}/$hutatsuPluginIndexCacheFileName',
      );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('hutatsu-idx-');
    cacheDir = Directory(
      '${root.path}/$hutatsuPluginIndexCacheSubdir',
    );
    cache = HutatsuPluginIndexDeviceCache(
      directoryProvider: () async => cacheDir,
      now: () => now,
    );
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  group('tulis-baca dasar', () {
    test('belum ada cache: read/floor null', () async {
      expect(await cache.read(), isNull);
      expect(await cache.floor(), isNull);
    });

    test('round-trip byte persis + etag + floor', () async {
      final bytes = indexBytes(now);
      await cache.write(bytes, '"v1"');
      final stored = await cache.read();
      expect(stored, isNotNull);
      expect(stored!.bytes, bytes);
      expect(stored.etag, '"v1"');
      final floor = await cache.floor();
      expect(floor, isNotNull);
      expect(floor!.generatedAt, now);
      expect(floor.sha256Hex, hutatsuPluginSha256Hex(bytes));
      // Nama/path tetap, tidak ada temp tertinggal.
      final names = await cacheDir
          .list()
          .map((e) => e.path.split('/').last)
          .toList();
      expect(names, [hutatsuPluginIndexCacheFileName]);
    });

    test('etag bentuk tidak sah dibuang, tidak disimpan',
        () async {
      await cache.write(indexBytes(now), '"v1"\r\nX-Evil: 1');
      final stored = await cache.read();
      expect(stored!.etag, isNull);
      final raw = await cacheFile().readAsString();
      expect(raw.contains('X-Evil'), isFalse);
    });

    test('envelope hanya metadata index, nol kredensial',
        () async {
      await cache.write(indexBytes(now), '"v1"');
      final raw = await cacheFile().readAsBytes();
      final headerEnd = raw.indexOf(0x0A, 7);
      final header = jsonDecode(
        utf8.decode(raw.sublist(7, headerEnd)),
      ) as Map<String, dynamic>;
      expect(
        header.keys.toSet(),
        {'v', 'etag', 'generatedAt', 'length', 'sha256'},
      );
    });
  });

  group('penolakan tulis tanpa menimpa cache bagus', () {
    test('index rusak/basi/kredensial ditolak, lama utuh',
        () async {
      final good = indexBytes(now);
      await cache.write(good, '"v1"');
      final before = await cacheFile().readAsBytes();

      await expectLater(
        cache.write(utf8.encode('bukan json'), '"v2"'),
        throwsFormatException,
      );
      await expectLater(
        cache.write(
          indexBytes(now.subtract(const Duration(days: 31))),
          '"v2"',
        ),
        throwsFormatException,
      );
      final credential = utf8.encode(jsonEncode({
        'schemaVersion': 1,
        'generatedAt': now.toUtc().toIso8601String(),
        'plugins': [manifestJson()],
        'apiKey': 'rahasia-fixture',
      }));
      await expectLater(
        cache.write(credential, '"v2"'),
        throwsFormatException,
      );
      expect(await cacheFile().readAsBytes(), before);
      expect((await cache.read())!.bytes, good);
    });

    test('di atas cap 1 MiB ditolak sebelum disk', () async {
      final huge = List<int>.filled(
        hutatsuPluginIndexMaxBytes + 1,
        0x20,
      );
      await expectLater(
        cache.write(huge, null),
        throwsFormatException,
      );
      expect(await cacheDir.exists(), isFalse);
    });

    test('rollback: lebih tua / segenerasi beda isi ditolak',
        () async {
      final good = indexBytes(now);
      await cache.write(good, '"v1"');
      await expectLater(
        cache.write(
          indexBytes(now.subtract(const Duration(hours: 1))),
          '"v0"',
        ),
        throwsFormatException,
      );
      await expectLater(
        cache.write(
          indexBytes(now, plugins: [
            manifestJson(id: 'contoh.lain'),
          ]),
          '"v1b"',
        ),
        throwsFormatException,
      );
      expect((await cache.read())!.bytes, good);
      // Segenerasi byte sama: etag boleh diperbarui.
      await cache.write(good, '"v1-refresh"');
      expect((await cache.read())!.etag, '"v1-refresh"');
      // Lebih baru: menimpa.
      final newer = indexBytes(now.add(const Duration(hours: 1)));
      await cache.write(newer, '"v2"');
      expect((await cache.read())!.bytes, newer);
    });

    test('tulis konkuren: yang terbaru menang, file utuh',
        () async {
      final older = indexBytes(now);
      final newer = indexBytes(now.add(const Duration(hours: 2)));
      final results = await Future.wait([
        cache.write(newer, '"v2"').then((_) => 'ok',
            onError: (_) => 'err'),
        cache.write(older, '"v1"').then((_) => 'ok',
            onError: (_) => 'err'),
      ]);
      expect(results, contains('ok'));
      expect((await cache.read())!.bytes, newer);
    });
  });

  group('korup/terpotong ditolak saat baca', () {
    Future<void> writeGood() => cache.write(indexBytes(now), '"v1"');

    test('body diubah satu byte: hash menolak', () async {
      await writeGood();
      final raw = await cacheFile().readAsBytes();
      raw[raw.length - 2] ^= 0x01;
      await cacheFile().writeAsBytes(raw, flush: true);
      await expectLater(cache.read(), throwsFormatException);
      await expectLater(cache.floor(), throwsFormatException);
    });

    test('terpotong: panjang menolak', () async {
      await writeGood();
      final raw = await cacheFile().readAsBytes();
      await cacheFile().writeAsBytes(
        raw.sublist(0, raw.length - 10),
        flush: true,
      );
      await expectLater(cache.read(), throwsFormatException);
    });

    test('header generatedAt dipalsukan: ikatan body menolak',
        () async {
      await writeGood();
      final raw = await cacheFile().readAsBytes();
      final headerEnd = raw.indexOf(0x0A, 7);
      final header = jsonDecode(
        utf8.decode(raw.sublist(7, headerEnd)),
      ) as Map<String, dynamic>;
      header['generatedAt'] =
          now.add(const Duration(days: 1)).toIso8601String();
      final forged = <int>[
        ...utf8.encode('HTIDX1\n'),
        ...utf8.encode(jsonEncode(header)),
        0x0A,
        ...raw.sublist(headerEnd + 1),
      ];
      await cacheFile().writeAsBytes(forged, flush: true);
      await expectLater(cache.read(), throwsFormatException);
    });

    test('file raksasa ditolak dari cap', () async {
      await cacheDir.create(recursive: true);
      await cacheFile().writeAsBytes(
        List<int>.filled(
          hutatsuPluginIndexCacheMaxFileBytes + 1,
          0x20,
        ),
        flush: true,
      );
      await expectLater(cache.read(), throwsFormatException);
    });

    test('symlink file cache ditolak', () async {
      await cacheDir.create(recursive: true);
      final elsewhere = File('${root.path}/elsewhere.bin');
      await elsewhere.writeAsBytes(indexBytes(now));
      await Link(cacheFile().path).create(elsewhere.path);
      await expectLater(cache.read(), throwsA(isA<FileSystemException>()));
      await expectLater(
        cache.write(indexBytes(now), '"v1"'),
        throwsA(isA<FileSystemException>()),
      );
      // Target symlink tidak ditimpa.
      expect(await elsewhere.readAsBytes(), indexBytes(now));
    });

    test('cache korup tidak menghalangi tulis index sah baru',
        () async {
      await cacheDir.create(recursive: true);
      await cacheFile().writeAsBytes(
        utf8.encode('sampah'),
        flush: true,
      );
      final good = indexBytes(now);
      await cache.write(good, '"v1"');
      expect((await cache.read())!.bytes, good);
    });

    test('temp yatim lama dibersihkan, temp segar tidak',
        () async {
      await cacheDir.create(recursive: true);
      final oldTemp = File(
        '${cacheDir.path}/.$hutatsuPluginIndexCacheFileName'
        '.tmp-1-1-1',
      );
      await oldTemp.writeAsString('yatims');
      await oldTemp.setLastModified(
        now.subtract(const Duration(hours: 2)),
      );
      final freshTemp = File(
        '${cacheDir.path}/.$hutatsuPluginIndexCacheFileName'
        '.tmp-1-2-2',
      );
      await freshTemp.writeAsString('berjalan');
      await freshTemp.setLastModified(now);
      await cache.write(indexBytes(now), '"v1"');
      expect(await oldTemp.exists(), isFalse);
      expect(await freshTemp.exists(), isTrue);
    });
  });

  group('integrasi fetcher', () {
    HutatsuPluginIndexFetcher fetcher({
      required HutatsuPluginIndexTransport transport,
      HutatsuPluginIndexDeviceCache? withCache,
      DateTime Function()? clock,
    }) {
      final c = withCache ?? cache;
      return HutatsuPluginIndexFetcher(
        config: HutatsuPluginIndexFetchConfig(primaryUrl: primary),
        transport: transport,
        cacheRead: c.read,
        cacheWrite: c.write,
        cacheFloorRead: c.floor,
        now: clock ?? () => now,
      );
    }

    HutatsuPluginIndexHttpResponse ok200(
      List<int> body, {
      Map<String, String> headers = const {},
    }) {
      return HutatsuPluginIndexHttpResponse(
        statusCode: 200,
        headers: headers,
        body: Stream.value(body),
      );
    }

    test('jaringan sah ditulis ke cache; offline sesudahnya '
        'disajikan dari cache', () async {
      final bytes = indexBytes(now);
      final online = fetcher(
        transport: (url, headers) async =>
            ok200(bytes, headers: {'etag': '"v1"'}),
      );
      final first = await online.fetch(context());
      expect(first.status, HutatsuPluginIndexFetchStatus.ok);
      expect(first.source, HutatsuPluginIndexSource.primary);
      expect((await cache.read())!.bytes, bytes);

      final offline = fetcher(
        transport: (url, headers) async =>
            throw const SocketException('offline fixture'),
      );
      final second = await offline.fetch(context());
      expect(second.status, HutatsuPluginIndexFetchStatus.ok);
      expect(second.source, HutatsuPluginIndexSource.cache);
      expect(second.index!.generatedAt, now);
      expect(second.retryAt, isNotNull);
    });

    test('ETag cache dikirim; 304 menyajikan cache', () async {
      await cache.write(indexBytes(now), '"v1"');
      Map<String, String>? seen;
      final f = fetcher(
        transport: (url, headers) async {
          seen = headers;
          return HutatsuPluginIndexHttpResponse(
            statusCode: 304,
            body: const Stream.empty(),
          );
        },
      );
      final result = await f.fetch(context());
      expect(seen!['if-none-match'], '"v1"');
      expect(result.source, HutatsuPluginIndexSource.cache);
    });

    test('cache korup + jaringan mati: status jujur, '
        'bukan layar kosong', () async {
      await cacheDir.create(recursive: true);
      await cacheFile().writeAsString('korup', flush: true);
      final f = fetcher(
        transport: (url, headers) async =>
            throw const SocketException('offline fixture'),
      );
      final result = await f.fetch(context());
      expect(result.isOk, isFalse);
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.networkFailed,
      );
    });

    test('cache basi: tidak disajikan, jaringan lebih baru '
        'menimpa', () async {
      final staleAt = now.subtract(const Duration(days: 31));
      // Tulis saat cache masih segar menurut jam tulis.
      final pastCache = HutatsuPluginIndexDeviceCache(
        directoryProvider: () async => cacheDir,
        now: () => staleAt,
      );
      await pastCache.write(indexBytes(staleAt), '"lama"');
      final fresh = indexBytes(now);
      final f = fetcher(
        transport: (url, headers) async => ok200(fresh),
      );
      final result = await f.fetch(context());
      expect(result.source, HutatsuPluginIndexSource.primary);
      expect((await cache.read())!.bytes, fresh);
    });

    test('jam mundur: floor menolak rollback walau cache '
        'tampak masa depan', () async {
      // Cache ditulis "besok" menurut jam sekarang.
      final tomorrow = now.add(const Duration(days: 2));
      final futureCache = HutatsuPluginIndexDeviceCache(
        directoryProvider: () async => cacheDir,
        now: () => tomorrow,
      );
      await futureCache.write(indexBytes(tomorrow), '"besok"');
      // Jaringan menawarkan index hari ini: sah menurut
      // parser, tetapi lebih tua dari cache terakhir
      // bagus -> rollback ditolak, cache tidak ditimpa.
      final f = fetcher(
        transport: (url, headers) async => ok200(indexBytes(now)),
      );
      final result = await f.fetch(context());
      expect(result.isOk, isFalse);
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.rollbackRejected,
      );
      expect((await cache.floor())!.generatedAt, tomorrow);
    });

    test('gagal tulis cache tidak membatalkan index sah',
        () async {
      // Direktori cache di bawah file biasa: create gagal.
      final blocker = File('${root.path}/blocker');
      await blocker.writeAsString('x');
      final broken = HutatsuPluginIndexDeviceCache(
        directoryProvider: () async =>
            Directory('${blocker.path}/cache'),
        now: () => now,
      );
      final bytes = indexBytes(now);
      final f = fetcher(
        withCache: broken,
        transport: (url, headers) async => ok200(bytes),
      );
      final result = await f.fetch(context());
      expect(result.status, HutatsuPluginIndexFetchStatus.ok);
      expect(result.source, HutatsuPluginIndexSource.primary);
      expect(result.index!.generatedAt, now);
    });

    test('gate Kids/incognito/identitas: nol transport, '
        'cache tidak disajikan', () async {
      await cache.write(
        indexBytes(now, plugins: [
          manifestJson(),
          manifestJson(id: 'contoh.dewasa', nsfw: true),
        ]),
        '"v1"',
      );
      var calls = 0;
      final f = fetcher(
        transport: (url, headers) async {
          calls++;
          return ok200(indexBytes(now));
        },
      );
      for (final blocked in [
        context(identityLoaded: false),
        context(isKids: true),
        context(isIncognito: true),
      ]) {
        final result = await f.fetch(blocked);
        expect(
          result.status,
          HutatsuPluginIndexFetchStatus.gateBlocked,
        );
        expect(result.visiblePlugins(blocked), isEmpty);
      }
      expect(calls, 0);
      // Konteks dewasa tanpa toggle: nsfw tetap tersaring
      // dari cache yang sama.
      final adult = await f.fetch(context());
      expect(
        adult.visiblePlugins(context()).map((p) => p.id),
        ['contoh.player'],
      );
      expect(
        adult
            .visiblePlugins(context(adultToggle18: true))
            .map((p) => p.id),
        ['contoh.player', 'contoh.dewasa'],
      );
      // visiblePlugins konteks Kids atas hasil dewasa pun
      // kosong total.
      expect(
        adult.visiblePlugins(context(isKids: true)),
        isEmpty,
      );
    });

    test('purge menghapus cache + floor', () async {
      await cache.write(indexBytes(now), '"v1"');
      await cache.purge();
      expect(await cache.read(), isNull);
      expect(await cache.floor(), isNull);
      expect(await cacheFile().exists(), isFalse);
    });
  });

  group('factory produksi siap suntik', () {
    test('client suntikan + cache suntikan ter-wire', () async {
      final bytes = indexBytes(now);
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        expect(request.method, 'GET');
        expect(request.headers.containsKey('authorization'),
            isFalse);
        expect(request.headers.containsKey('cookie'), isFalse);
        return http.Response.bytes(
          bytes,
          200,
          headers: {'etag': '"v1"'},
        );
      });
      final f = hutatsuPluginIndexProductionFetcher(
        client: client,
        cache: cache,
        config: HutatsuPluginIndexFetchConfig(primaryUrl: primary),
        now: () => now,
      );
      final result = await f.fetch(context());
      expect(result.status, HutatsuPluginIndexFetchStatus.ok);
      expect(requests, 1);
      expect((await cache.read())!.bytes, bytes);
    });
  });
}
