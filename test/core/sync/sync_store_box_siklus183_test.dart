import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('ss183'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed cloud_sync fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(HiveSyncStateStore.boxName);
    await foreign.put('u1:cursor', 'v');
    final store = HiveSyncStateStore();
    final loaded = await store.load('u1');
    expect(loaded.cursor, 0); expect(loaded.queue, isEmpty);
    // Main jarum139 semantics: foreign box write throws
    // sync_unavailable, never inert-silent; box intact.
    await expectLater(store.save('u1', SyncPersistedState(cursor: 9, lastSyncAtMs: 5)), throwsA(isA<SyncException>()));
    await expectLater(store.clear('u1'), throwsA(isA<SyncException>()));
    expect(foreign.length, 1); expect(foreign.get('u1:cursor'), 'v');
  });
  test('mistyped cloud_sync defaults then overwrite', () async {
    final box = await Hive.openBox<dynamic>(HiveSyncStateStore.boxName);
    await box.put('u1:cursor', 'x');
    await box.put('u1:queue', 42);
    await box.put('u1:last_sync', 'y');
    final store = HiveSyncStateStore();
    final loaded = await store.load('u1');
    expect(loaded.cursor, 0); expect(loaded.queue, isEmpty);
    expect(loaded.lastSyncAtMs, isNull);
    await store.save('u1', SyncPersistedState(cursor: 7));
    expect((await store.load('u1')).cursor, 7);
  });
  test('Object cloud_sync write read clear', () async {
    await Hive.openBox<Object>(HiveSyncStateStore.boxName);
    final store = HiveSyncStateStore();
    await store.save('u1', SyncPersistedState(cursor: 3, lastSyncAtMs: 11));
    final loaded = await store.load('u1');
    expect(loaded.cursor, 3); expect(loaded.lastSyncAtMs, 11);
    await store.clear('u1');
    expect((await store.load('u1')).cursor, 0);
  });
  test('Object? and closed cloud_sync write read', () async {
    await Hive.openBox<Object?>(HiveSyncStateStore.boxName);
    final store = HiveSyncStateStore();
    await store.save('u2', SyncPersistedState(cursor: 4));
    expect((await store.load('u2')).cursor, 4);
    await Hive.box<Object?>(HiveSyncStateStore.boxName).close();
    expect((await store.load('u2')).cursor, 4);
    await store.save('u2', SyncPersistedState(cursor: 6));
    expect((await store.load('u2')).cursor, 6);
  });
}
