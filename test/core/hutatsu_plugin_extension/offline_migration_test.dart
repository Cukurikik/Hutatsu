import 'dart:convert';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart' as ed;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

void main() {
  final seed = Uint8List.fromList(List<int>.generate(32, (i) => i + 7));
  final priv = ed.newKeyFromSeed(seed);
  final pub = ed.public(priv).bytes;
  final now = DateTime.utc(2026, 12, 19, 12);

  String signed({
    String generatedAt = '2026-12-19T00:00:00.000Z',
    String siteId = 'animeku',
    bool nsfw = false,
  }) {
    final payload = <String, Object?>{
      'schemaVersion': 2,
      'channel': 'official',
      'generatedAt': generatedAt,
      'entries': [
        {
          'channel': 'official',
          'siteId': siteId,
          'version': '1.2.3',
          'fileName': '$siteId-1.2.3.apk',
          'sha256': 'a' * 64,
          'size': 1234,
          'nsfw': nsfw,
          'key': 'ext-packages/official/$siteId/1.2.3/$siteId-1.2.3.apk',
          'verified': true,
          'quarantineUntil': null,
        },
      ],
    };
    final sig = ed.sign(
        priv, Uint8List.fromList(utf8.encode(hutatsuExtCanonicalJson(payload))));
    return jsonEncode({
      ...payload,
      'signature': {
        'alg': 'Ed25519',
        'keyId': 'hutatsu-ext-test',
        'value': base64Encode(sig),
        'publicKey': base64Encode(pub),
      },
    });
  }

  HutatsuExtOfflineIndex build({
    required HutatsuExtIndexFetcher fetcher,
    String? cache,
    String? bundled,
    List<HutatsuExtPackageResolver> mirrors = const [],
    void Function(String)? onWrite,
  }) {
    return HutatsuExtOfflineIndex(
      primary: HutatsuExtPackageResolver('https://ext.hutatsu.example'),
      mirrors: mirrors,
      bundledIndexText: bundled,
      expectedPublicKey: pub,
      expectedKeyId: 'hutatsu-ext-test',
      fetcher: fetcher,
      readCache: (_) async => cache,
      writeCache: (_, text) async => onWrite?.call(text),
      clock: () => now,
    );
  }

  group('offline index R2.4', () {
    test('utama segar menang dan menulis cache', () async {
      String? written;
      final loader = build(
        fetcher: (_) async => signed(),
        onWrite: (text) => written = text,
      );
      final result = await loader.load(HutatsuExtPackageChannel.official);
      expect(result.status.source, HutatsuExtIndexSource.primary);
      expect(result.index!.entries.single.siteId, 'animeku');
      expect(written, isNotNull);
    });

    test('utama mati, cermin sah dipakai', () async {
      final loader = build(
        mirrors: [HutatsuExtPackageResolver('https://mirror.example')],
        fetcher: (url) async {
          if (url.host == 'ext.hutatsu.example') throw StateError('down');
          return signed();
        },
      );
      final result = await loader.load(HutatsuExtPackageChannel.official);
      expect(result.status.source, HutatsuExtIndexSource.mirror);
    });

    test('semua jaringan mati: cache terakhir bagus, status jujur',
        () async {
      final loader = build(
        cache: signed(generatedAt: '2026-12-18T00:00:00.000Z'),
        fetcher: (_) async => throw StateError('offline'),
      );
      final result = await loader.load(HutatsuExtPackageChannel.official);
      expect(result.status.source, HutatsuExtIndexSource.cache);
      expect(result.status.failure, HutatsuExtIndexFailure.network);
      expect(result.status.nextRetryDelay, const Duration(minutes: 1));
      expect(result.index, isNotNull);
    });

    test('index jaringan lebih tua dari cache ditolak anti-rollback',
        () async {
      final loader = build(
        cache: signed(generatedAt: '2026-12-19T00:00:00.000Z'),
        fetcher: (_) async =>
            signed(generatedAt: '2026-12-17T00:00:00.000Z'),
      );
      final result = await loader.load(HutatsuExtPackageChannel.official);
      expect(result.status.source, HutatsuExtIndexSource.cache);
      expect(result.status.failure, HutatsuExtIndexFailure.rollback);
    });

    test('segenerasi sama isi beda tidak menimpa cache', () async {
      final loader = build(
        cache: signed(),
        fetcher: (_) async => signed(siteId: 'donghua'),
      );
      final result = await loader.load(HutatsuExtPackageChannel.official);
      expect(result.index!.entries.single.siteId, 'animeku');
      expect(result.status.failure, HutatsuExtIndexFailure.rollback);
    });

    test('cache rusak + jaringan mati: bawaan sah dipakai', () async {
      final loader = build(
        cache: '{"rusak":true}',
        bundled: signed(generatedAt: '2026-12-10T00:00:00.000Z'),
        fetcher: (_) async => throw StateError('offline'),
      );
      final result = await loader.load(HutatsuExtPackageChannel.official);
      expect(result.status.source, HutatsuExtIndexSource.bundled);
    });

    test('semua gagal: kosong jujur, bukan karangan', () async {
      final loader = build(
        cache: signed(generatedAt: '2026-10-01T00:00:00.000Z'),
        bundled: signed(generatedAt: '2026-10-01T00:00:00.000Z'),
        fetcher: (_) async => 'bukan json',
      );
      final result = await loader.load(HutatsuExtPackageChannel.official);
      expect(result.index, isNull);
      expect(result.status.source, HutatsuExtIndexSource.none);
      expect(result.status.entryCount, 0);
    });

    test('bawaan lebih baru dari cache menang sesudah update aplikasi',
        () async {
      final loader = build(
        cache: signed(generatedAt: '2026-12-15T00:00:00.000Z'),
        bundled: signed(generatedAt: '2026-12-18T00:00:00.000Z'),
        fetcher: (_) async => throw StateError('offline'),
      );
      final result = await loader.load(HutatsuExtPackageChannel.official);
      expect(result.status.source, HutatsuExtIndexSource.bundled);
    });

    test('gate tampil fail-closed + nsfw toggle', () async {
      final loader = build(fetcher: (_) async => signed(nsfw: true));
      final result = await loader.load(HutatsuExtPackageChannel.official);
      final index = result.index!;
      expect(
        HutatsuExtOfflineIndex.visibleEntries(index,
            identityLoaded: true,
            kidsProfile: true,
            incognito: false,
            adultToggleOn: true),
        isEmpty,
      );
      expect(
        HutatsuExtOfflineIndex.visibleEntries(index,
            identityLoaded: true,
            kidsProfile: false,
            incognito: false,
            adultToggleOn: false),
        isEmpty,
      );
      expect(
        HutatsuExtOfflineIndex.visibleEntries(index,
            identityLoaded: true,
            kidsProfile: false,
            incognito: false,
            adultToggleOn: true),
        hasLength(1),
      );
    });

    test('backoff berlipat cap 6 jam, Retry-After cap 7 hari', () {
      expect(HutatsuExtOfflineIndex.retryDelay(0),
          const Duration(minutes: 1));
      expect(HutatsuExtOfflineIndex.retryDelay(3),
          const Duration(minutes: 8));
      expect(HutatsuExtOfflineIndex.retryDelay(99),
          const Duration(hours: 6));
      expect(
        HutatsuExtOfflineIndex.retryDelay(0,
            retryAfter: const Duration(days: 30)),
        const Duration(days: 7),
      );
    });

    test('cermin duplikat utama ditolak', () {
      expect(
        () => build(
          mirrors: [HutatsuExtPackageResolver('https://ext.hutatsu.example')],
          fetcher: (_) async => signed(),
        ),
        throwsArgumentError,
      );
    });
  });

  group('migrasi R2 R2.4', () {
    HutatsuExtMigrationItem item(
      String site, {
      int size = 100,
      String? sha,
      HutatsuExtPackageChannel channel = HutatsuExtPackageChannel.official,
    }) {
      return HutatsuExtMigrationItem(
        channel: channel,
        siteId: site,
        version: '1.0.0',
        fileName: '$site-1.0.0.apk',
        sha256: sha ?? 'b' * 64,
        size: size,
      );
    }

    test('skip hash cocok, konflik tidak ditimpa, blacklist ditolak', () {
      final plan = planHutatsuExtMigration(
        [item('animeku'), item('donghua'), item('animeindo'), item('filmku')],
        [
          HutatsuExtExistingObject(
              key: item('animeku').key, sha256: 'b' * 64, size: 100),
          HutatsuExtExistingObject(
              key: item('donghua').key, sha256: 'c' * 64, size: 100),
        ],
      );
      expect(plan.countOf(HutatsuExtMigrationAction.skipPresent), 1);
      expect(plan.countOf(HutatsuExtMigrationAction.conflict), 1);
      expect(plan.countOf(HutatsuExtMigrationAction.reject), 1);
      expect(plan.countOf(HutatsuExtMigrationAction.upload), 1);
      expect(plan.batches.single.single.siteId, 'filmku');
    });

    test('batch berbatas byte+jumlah, urutan utuh', () {
      final plan = planHutatsuExtMigration(
        [item('satu', size: 60), item('dua', size: 60), item('tiga', size: 10)],
        const [],
        maxBatchBytes: 100,
        maxBatchItems: 50,
      );
      expect(plan.batches, hasLength(2));
      expect(plan.uploadBytes, 130);
    });

    test('checkpoint tanpa bukti objek tidak dipercaya', () {
      final target = item('animeku');
      final plan = planHutatsuExtMigration(
        [target],
        const [],
        completedKeys: {target.key},
      );
      expect(plan.countOf(HutatsuExtMigrationAction.upload), 1);
    });

    test('objek R2 duplikat beda hash jadi konflik', () {
      final target = item('animeku');
      final plan = planHutatsuExtMigration([target], [
        HutatsuExtExistingObject(
            key: target.key, sha256: 'b' * 64, size: 100),
        HutatsuExtExistingObject(
            key: target.key, sha256: 'c' * 64, size: 100),
      ]);
      expect(plan.countOf(HutatsuExtMigrationAction.conflict), 1);
    });

    test('komunitas ke karantina, duplikat ditolak', () {
      final community =
          item('komunitas', channel: HutatsuExtPackageChannel.community);
      expect(community.key, startsWith('ext-quarantine/community/'));
      final plan = planHutatsuExtMigration([community, community], const []);
      expect(plan.countOf(HutatsuExtMigrationAction.upload), 1);
      expect(plan.countOf(HutatsuExtMigrationAction.reject), 1);
    });
  });
}
