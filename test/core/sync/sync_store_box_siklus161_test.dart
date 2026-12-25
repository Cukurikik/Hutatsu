import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('syncstore161');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String cloud_sync_v1 load empty save/clear zero-write',
      () async {
    final foreign = await Hive.openBox<String>(HiveSyncStateStore.boxName);
    await foreign.put('k', 'v');
    final store = HiveSyncStateStore();
    final loaded = await store.load('u1');
    expect(loaded.queue, isEmpty);
    expect(loaded.cursor, 0);
    await expectLater(store.save('u1', SyncPersistedState(cursor: 9)), throwsA(isA<SyncException>()));
    await expectLater(store.clear('u1'), throwsA(isA<SyncException>()));
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int cloud_sync_v1 load empty zero-write', () async {
    final foreign = await Hive.openBox<int>(HiveSyncStateStore.boxName);
    await foreign.put('k', 7);
    final store = HiveSyncStateStore();
    expect((await store.load('u1')).cursor, 0);
    await expectLater(store.save('u1', SyncPersistedState(cursor: 9)), throwsA(isA<SyncException>()));
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign Object cloud_sync_v1 is whitelist round-trip', () async {
    await Hive.openBox<Object>(HiveSyncStateStore.boxName);
    final store = HiveSyncStateStore();
    await store.save('u1', SyncPersistedState(cursor: 9, lastSyncAtMs: 5));
    final loaded = await store.load('u1');
    expect(loaded.cursor, 9);
    expect(loaded.lastSyncAtMs, 5);
    await store.clear('u1');
    expect((await store.load('u1')).cursor, 0);
  });
  test('mistyped dynamic degrades empty; dynamic round-trip', () async {
    final box = await Hive.openBox<dynamic>(HiveSyncStateStore.boxName);
    await box.put('u1:queue', 42);
    await box.put('u1:cursor', 'junk');
    final store = HiveSyncStateStore();
    final loaded = await store.load('u1');
    expect(loaded.queue, isEmpty);
    expect(loaded.cursor, 0);
    await store.save('u1', SyncPersistedState(cursor: 3));
    expect((await store.load('u1')).cursor, 3);
  });
}
