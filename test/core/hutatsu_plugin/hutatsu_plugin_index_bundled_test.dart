import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart'
    show AssetBundle, ByteData, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_index_hub.dart';

final now = DateTime.utc(2026, 12, 19, 7);

List<int> indexBytes(
  DateTime generatedAt, {
  String id = 'resmi.satu',
  bool empty = false,
}) {
  return utf8.encode(
    jsonEncode({
      'schemaVersion': 1,
      'generatedAt': generatedAt.toUtc().toIso8601String(),
      'plugins': empty
          ? <Object?>[]
          : [
              {
                'schemaVersion': 1,
                'id': id,
                'name': 'Resmi Satu',
                'version': '1.0.0',
                'kind': 'player',
                'capabilities': ['playbackProvide'],
                'entry': 'https://example.com/resmi/entry.json',
                'artifact': 'https://example.com/resmi/artifact.zip',
                'sha256': 'a' * 64,
                'entrySha256': 'b' * 64,
                'nsfw': false,
                'minAppVersion': '2.0.0',
              },
            ],
    }),
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: false,
    currentAppVersion: '2.3.7',
  );
}

class _FakeBundle extends AssetBundle {
  _FakeBundle(this.bytes);

  List<int> bytes;
  var loads = 0;
  var failNext = false;

  @override
  Future<ByteData> load(String key) async {
    loads++;
    expect(key, hutatsuPluginIndexBundledAssetPath);
    if (failNext) {
      failNext = false;
      throw StateError('asset hilang');
    }
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

HutatsuPluginIndexFetcher fetcher({
  required HutatsuPluginIndexBundledRead bundledRead,
  int status = 500,
  List<int>? networkBytes,
  HutatsuPluginIndexCacheRead? cacheRead,
}) {
  return HutatsuPluginIndexFetcher(
    config: HutatsuPluginIndexFetchConfig(
      primaryUrl: Uri.parse(
        'https://assets.example.com/ext-index/plugins/index.json',
      ),
    ),
    transport: (url, headers) async {
      return HutatsuPluginIndexHttpResponse(
        statusCode: status,
        body: Stream.value(networkBytes ?? const []),
      );
    },
    cacheRead: cacheRead,
    bundledRead: bundledRead,
    now: () => now,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('pembaca asset bawaan', () {
    test('byte persis, di-cache, muatan konkuren satu', () async {
      final bytes = indexBytes(now);
      final bundle = _FakeBundle(bytes);
      final reader = HutatsuPluginIndexBundledAsset(bundle: bundle);

      final results = await Future.wait([
        reader.read(),
        reader.read(),
        reader.read(),
      ]);
      expect(results.first, bytes);
      expect(bundle.loads, 1);
      expect(await reader.read(), bytes);
      expect(bundle.loads, 1);
      expect(() => results.first!.add(0), throwsUnsupportedError);
    });

    test('kegagalan tidak di-cache, percobaan berikut bisa', () async {
      final bundle = _FakeBundle(indexBytes(now))..failNext = true;
      final reader = HutatsuPluginIndexBundledAsset(bundle: bundle);

      await expectLater(reader.read(), throwsStateError);
      expect(await reader.read(), isNotNull);
      expect(bundle.loads, 2);
    });

    test('asset melebihi cap parser ditolak sebelum disalin', () async {
      final bundle = _FakeBundle(
        List<int>.filled(hutatsuPluginIndexMaxBytes + 1, 0x20),
      );
      final reader = HutatsuPluginIndexBundledAsset(bundle: bundle);

      await expectLater(reader.read(), throwsStateError);
    });

    test('asset nyata terdaftar dan jujur', () async {
      final data = await rootBundle.load(
        hutatsuPluginIndexBundledAssetPath,
      );
      final raw = utf8.decode(
        data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        ),
      );
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded.keys.toSet(), {
        'schemaVersion',
        'generatedAt',
        'plugins',
      });
      expect(decoded['schemaVersion'], 1);
      final plugins = decoded['plugins'] as List<dynamic>;
      final generatedAt = DateTime.parse(
        decoded['generatedAt'] as String,
      );
      if (plugins.isEmpty) {
        // Benih kosong: ditolak parser, bukan katalog
        // karangan. Snapshot rilis mengganti isi asset.
        final result = hutatsuPluginParseIndex(
          raw,
          now: generatedAt,
          maxAge: hutatsuPluginIndexBundledMaxAge,
        );
        expect(result.reject, HutatsuPluginIndexReject.emptyPlugins);
      } else {
        final result = hutatsuPluginParseIndex(
          raw,
          now: generatedAt,
          maxAge: hutatsuPluginIndexBundledMaxAge,
        );
        expect(result.isOk, isTrue);
      }
    });
  });

  group('rantai fetch dengan index bawaan', () {
    test('jaringan gagal: bawaan basi 60 hari disajikan', () async {
      final result = await fetcher(
        bundledRead: () async => indexBytes(
          now.subtract(const Duration(days: 60)),
        ),
      ).fetch(context());

      expect(result.status, HutatsuPluginIndexFetchStatus.ok);
      expect(result.source, HutatsuPluginIndexSource.bundled);
      expect(result.index!.plugins.single.id, 'resmi.satu');
    });

    test('bawaan lebih tua dari 180 hari tidak disajikan', () async {
      final result = await fetcher(
        bundledRead: () async => indexBytes(
          now.subtract(const Duration(days: 181)),
        ),
      ).fetch(context());

      expect(result.index, isNull);
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.networkFailed,
      );
    });

    test('bawaan masa depan jauh dan kosong ditolak', () async {
      final future = await fetcher(
        bundledRead: () async =>
            indexBytes(now.add(const Duration(hours: 48))),
      ).fetch(context());
      expect(future.index, isNull);

      final empty = await fetcher(
        bundledRead: () async => indexBytes(now, empty: true),
      ).fetch(context());
      expect(empty.index, isNull);
    });

    test('cache lebih baru menang atas bawaan', () async {
      final result = await fetcher(
        bundledRead: () async => indexBytes(
          now.subtract(const Duration(days: 60)),
          id: 'resmi.bawaan',
        ),
        cacheRead: () async => (
          bytes: indexBytes(
            now.subtract(const Duration(days: 1)),
            id: 'resmi.cache',
          ),
          etag: null,
        ),
      ).fetch(context());

      expect(result.source, HutatsuPluginIndexSource.cache);
      expect(result.index!.plugins.single.id, 'resmi.cache');
    });

    test(
      'jaringan lebih tua dari bawaan ditolak rollback',
      () async {
        final result = await fetcher(
          status: 200,
          networkBytes: indexBytes(
            now.subtract(const Duration(days: 90)),
            id: 'resmi.lama',
          ),
          bundledRead: () async => indexBytes(
            now.subtract(const Duration(days: 60)),
          ),
        ).fetch(context());

        expect(result.source, HutatsuPluginIndexSource.bundled);
        expect(result.index!.plugins.single.id, 'resmi.satu');
      },
    );

    test('gate Kids/incognito: asset tidak dibaca sama sekali', () async {
      var reads = 0;
      Future<List<int>?> bundledRead() async {
        reads++;
        return indexBytes(now);
      }

      final kids = await fetcher(bundledRead: bundledRead)
          .fetch(context(isKids: true));
      final incognito = await fetcher(bundledRead: bundledRead)
          .fetch(context(isIncognito: true));
      final unloaded = await fetcher(bundledRead: bundledRead)
          .fetch(context(identityLoaded: false));

      expect(reads, 0);
      for (final result in [kids, incognito, unloaded]) {
        expect(
          result.status,
          HutatsuPluginIndexFetchStatus.gateBlocked,
        );
        expect(result.index, isNull);
      }
    });

    test('pembaca asset melempar: status jujur tanpa index', () async {
      final result = await fetcher(
        bundledRead: () async => throw StateError('hilang'),
      ).fetch(context());

      expect(result.index, isNull);
      expect(
        result.status,
        HutatsuPluginIndexFetchStatus.networkFailed,
      );
    });
  });

  group('parser umur bawaan', () {
    test('maxAge di bawah bawaan tidak melonggarkan', () {
      final raw = utf8.decode(
        indexBytes(now.subtract(const Duration(days: 60))),
      );
      final result = hutatsuPluginParseIndex(
        raw,
        now: now,
        maxAge: const Duration(days: 1),
      );
      expect(result.reject, HutatsuPluginIndexReject.generatedAtStale);
    });
    test('maxAge raksasa dijepit ke umur maksimum bawaan', () {
      final raw = utf8.decode(
        indexBytes(now.subtract(const Duration(days: 181))),
      );
      final result = hutatsuPluginParseIndex(
        raw,
        now: now,
        maxAge: const Duration(days: 3650),
      );
      expect(result.reject, HutatsuPluginIndexReject.generatedAtStale);
    });
  });

  group('hub produksi', () {
    test(
      'origin gagal: hub menyajikan index bawaan offline',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'bundled_hub_',
        );
        addTearDown(() => dir.delete(recursive: true));
        final cache = HutatsuPluginIndexDeviceCache(
          directoryProvider: () async => dir,
          now: () => now,
        );
        final hub = HutatsuPluginIndexHub(
          cache: cache,
          client: MockClient((request) async {
            return http.Response('gagal', 500);
          }),
          bundledRead: () async => indexBytes(
            now.subtract(const Duration(days: 60)),
          ),
          contextProvider: context,
        );

        final result = await hub.load();

        expect(result.status, HutatsuPluginIndexFetchStatus.ok);
        expect(result.source, HutatsuPluginIndexSource.bundled);
      },
    );
  });
}
