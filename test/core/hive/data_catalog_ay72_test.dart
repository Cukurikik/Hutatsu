import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/data_catalog.dart';
import 'package:hutatsu/core/share/saved_links_store.dart';
import 'package:hutatsu/core/storage/degradation_policy.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('AY72 katalog skema', () {
    test('entri rahasia tidak boleh sync/ekspor/backup/LAN', () {
      const bad = DataCollectionEntry(
        name: 'vault',
        owner: DataOwner.account,
        identityKey: 'accountId',
        sync: true,
        export: false,
        backup: true,
        lan: false,
        retentionDays: -1,
        schemaVersion: 1,
        cascadeDelete: true,
        dataClass: DataClass.secret,
      );
      expect(validateDataCatalog([bad]), isNotEmpty);
    });

    test('duplikat, tanpa identitas, versi nol ditolak', () {
      DataCollectionEntry e(String name, String id, int v) =>
          DataCollectionEntry(
            name: name,
            owner: DataOwner.profile,
            identityKey: id,
            sync: false,
            export: true,
            backup: false,
            lan: false,
            retentionDays: 30,
            schemaVersion: v,
            cascadeDelete: true,
            dataClass: DataClass.normal,
          );
      expect(validateDataCatalog([e('a', 'profileId', 1), e('a', 'profileId', 1)]),
          isNotEmpty);
      expect(validateDataCatalog([e('b', '', 1)]), isNotEmpty);
      expect(validateDataCatalog([e('c', 'profileId', 0)]), isNotEmpty);
      expect(validateDataCatalog([e('d', 'profileId', 1)]), isEmpty);
    });

    test('box baru tak terdaftar terdeteksi, katalog bawaan sah', () {
      expect(validateDataCatalog(hutatsuDataCatalog), isEmpty);
      expect(
        unregisteredDataCollections(
          {'saved_links', 'box_baru_xyz'},
          hutatsuDataCatalog,
        ),
        ['box_baru_xyz'],
      );
      final saved = hutatsuDataCatalog.singleWhere(
        (e) => e.name == 'saved_links',
      );
      expect(saved.sync, isFalse);
      expect(saved.cascadeDelete, isTrue);
    });
  });

  group('AY72 kontrak degradasi', () {
    test('ENOSPC bukan korupsi, salinan penyelamat tak dihapus dulu', () {
      final d = classifyDiskFailure('write failed: No space left on device');
      expect(d.kind, DiskFailureKind.outOfSpace);
      expect(d.quarantineBox, isFalse);
      expect(d.deleteRescueCopyFirst, isFalse);
      expect(classifyDiskFailure('HiveError: unknown typeId').kind,
          DiskFailureKind.corrupt);
    });

    test('umur negatif basi, stamp masa depan di-clamp', () {
      expect(isCacheFresh(age: const Duration(seconds: -5),
          ttl: const Duration(minutes: 5)), isFalse);
      expect(isCacheFresh(age: const Duration(minutes: 1),
          ttl: const Duration(minutes: 5)), isTrue);
      expect(clampFutureStampMs(9999999999999, nowMs: 1000), 1000);
      expect(clampFutureStampMs(500, nowMs: 1000), 500);
    });

    test('backend mati cache-dulu, retry terbatas', () {
      final d = backendOutageDecision(hasCache: true, attempt: 0);
      expect(d.serveCache, isTrue);
      expect(d.retryAfter, isNotNull);
      expect(backendOutageDecision(hasCache: false, attempt: 99).retryAfter,
          isNull);
    });
  });

  group('AY72 kuota payload ruang', () {
    test('planner pecah >32KB idempoten berurutan', () {
      final plan = planPayloadChunks(
        identity: 'akun1/profil1/history',
        totalBytes: 32 * 1024 * 2 + 5,
      );
      expect(plan.length, 3);
      expect(plan.map((c) => c.bytes), [32768, 32768, 5]);
      expect(plan.map((c) => c.index), [0, 1, 2]);
      expect(plan.first.id,
          planPayloadChunks(identity: 'akun1/profil1/history',
                  totalBytes: 32 * 1024 * 2 + 5)
              .first
              .id);
      expect(planPayloadChunks(identity: 'x', totalBytes: 0), isEmpty);
    });

    test('kuota dinyatakan sebelum kirim, ruang unknown jujur', () {
      final q = quotaStatement(usedBytes: 30000, limitBytes: 32768,
          incomingBytes: 5000);
      expect(q.fits, isFalse);
      expect(q.remainingBytes, 2768);
      final a = storageAccounting([
        const StorageSlice(name: 'video', bytes: 100),
        const StorageSlice(name: 'bab', bytes: null),
        const StorageSlice(name: 'cache', bytes: 50),
      ]);
      expect(a.knownBytes, 150);
      expect(a.unknownCount, 1);
    });
  });

  group('AY72 saved-links purge + tanda terima cap', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay72_saved_links');
      Hive.init(dir.path);
      await SavedLinksStore.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('purge profil hapus hanya profil itu, id daur ulang kosong',
        () async {
      var profile = const ProfileId('p1');
      final store = SavedLinksStore(currentProfileId: () => profile);
      await store.save('https://example.com/a');
      profile = const ProfileId('p2');
      await store.save('https://example.com/b');
      await store.purgeProfile(const ProfileId('p1'));
      profile = const ProfileId('p1');
      expect(store.all(), isEmpty);
      profile = const ProfileId('p2');
      expect(store.all().single.url, contains('example.com/b'));
    });

    test('cap usir tertua dilaporkan di tanda terima', () async {
      var now = 0;
      final store = SavedLinksStore(nowMs: () => ++now);
      for (var i = 0; i < SavedLinksStore.maxLinks; i++) {
        await store.save('https://example.com/$i');
      }
      final receipt = await store.saveWithReceipt('https://example.com/new');
      expect(receipt.isNew, isTrue);
      expect(receipt.evicted, 1);
      expect(store.all().length, SavedLinksStore.maxLinks);
    });
  });
}
