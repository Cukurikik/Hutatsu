// jarum140: HiveSyncStateStore + persistedDeviceId atas box
// bersama cloud_sync_v1 yang terbuka tipe asing tidak boleh
// throw HiveError mentah. Doc sync_store: corrupt degrades
// empty instead of trapping sync forever; save/clear/device-id
// yang tidak tersimpan harus error eksplisit, box asing utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_lease.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum140');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Matcher syncUnavailable() => throwsA(
        isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable'),
      );

  group('jarum140 cloud_sync_v1 bersama tipe asing fail-closed', () {
    test('Box<String> asing: load kosong, save/clear/deviceId '
        'SyncException, box utuh', () async {
      final foreign =
          await Hive.openBox<String>(HiveSyncStateStore.boxName);
      await foreign.put('foreign', 'keep');
      final store = HiveSyncStateStore();

      final loaded = await store.load('user-1');
      expect(loaded.queue, isEmpty);
      expect(loaded.mirror, isEmpty);
      expect(loaded.conflicts, isEmpty);
      expect(loaded.blockedHashes, isEmpty);
      expect(loaded.cursor, 0);
      expect(loaded.lastSyncAtMs, isNull);

      await expectLater(
        store.save('user-1', SyncPersistedState(cursor: 7)),
        syncUnavailable(),
      );
      await expectLater(store.clear('user-1'), syncUnavailable());
      await expectLater(
        ProfileSyncLeaseGate.persistedDeviceId(),
        syncUnavailable(),
      );
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('dynamic terbaca-tertulis-terhapus + device_id sah utuh',
        () async {
      final store = HiveSyncStateStore();
      await store.save(
        'user-1',
        SyncPersistedState(cursor: 42, lastSyncAtMs: 1234),
      );
      final loaded = await store.load('user-1');
      expect(loaded.cursor, 42);
      expect(loaded.lastSyncAtMs, 1234);
      expect((await store.load('user-2')).cursor, 0);

      final id = await ProfileSyncLeaseGate.persistedDeviceId();
      expect(id, isNotEmpty);
      expect(await ProfileSyncLeaseGate.persistedDeviceId(), id);

      await store.clear('user-1');
      final cleared = await store.load('user-1');
      expect(cleared.cursor, 0);
      expect(cleared.lastSyncAtMs, isNull);
      // clear per-account tidak menghapus device_id bersama.
      expect(await ProfileSyncLeaseGate.persistedDeviceId(), id);
    });

    test('Box<Object?> dan Box<Object> terbaca-tertulis', () async {
      final store = HiveSyncStateStore();
      await Hive.openBox<Object?>(HiveSyncStateStore.boxName);
      await store.save('user-1', SyncPersistedState(cursor: 5));
      expect((await store.load('user-1')).cursor, 5);
      final id = await ProfileSyncLeaseGate.persistedDeviceId();
      expect(await ProfileSyncLeaseGate.persistedDeviceId(), id);
      await Hive.close();
      Hive.init(dir.path);

      await Hive.openBox<Object>(HiveSyncStateStore.boxName);
      await store.save('user-1', SyncPersistedState(cursor: 9));
      expect((await store.load('user-1')).cursor, 9);
      await store.clear('user-1');
      expect((await store.load('user-1')).cursor, 0);
    });
  });
}
