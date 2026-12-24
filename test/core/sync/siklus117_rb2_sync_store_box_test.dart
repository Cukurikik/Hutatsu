import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

// Siklus117 RB2 lime: a foreign-typed open cloud_sync box
// must not crash HiveSyncStateStore. Load fails closed to an
// empty state, save/clear are inert with zero writes to the
// foreign box, junk values decode to defaults, and valid
// per-account values round-trip exactly.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late HiveSyncStateStore store;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('sync117');
    Hive.init(tmp.path);
    store = HiveSyncStateStore();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  SyncPersistedState sample() => SyncPersistedState(
        blockedHashes: {'item1': 'hash1'},
        cursor: 42,
        lastSyncAtMs: 123456,
      );

  test('foreign-typed box: load empty, save/clear inert, untouched',
      () async {
    final foreign =
        await Hive.openBox<int>(HiveSyncStateStore.boxName);
    await foreign.put('keep', 7);
    final loaded = await store.load('user-a');
    expect(loaded.queue, isEmpty);
    expect(loaded.mirror, isEmpty);
    expect(loaded.conflicts, isEmpty);
    expect(loaded.blockedHashes, isEmpty);
    expect(loaded.cursor, 0);
    expect(loaded.lastSyncAtMs, isNull);
    // Main semantics (jarum139-141): writes to a foreign box
    // throw SyncException sync_unavailable, never inert-silent.
    await expectLater(
      store.save('user-a', sample()),
      throwsA(isA<SyncException>()
          .having((e) => e.code, 'code', 'sync_unavailable')),
    );
    await expectLater(
      store.clear('user-a'),
      throwsA(isA<SyncException>()
          .having((e) => e.code, 'code', 'sync_unavailable')),
    );
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
  });

  test('junk values decode to defaults', () async {
    final box = await Hive.openBox(HiveSyncStateStore.boxName);
    await box.put('user-a:queue', 99);
    await box.put('user-a:mirror', 'not json');
    await box.put('user-a:conflicts', '{"x":1}');
    await box.put('user-a:blocked', '[1,2]');
    await box.put('user-a:cursor', 'junk');
    await box.put('user-a:last_sync', true);
    final loaded = await store.load('user-a');
    expect(loaded.queue, isEmpty);
    expect(loaded.mirror, isEmpty);
    expect(loaded.conflicts, isEmpty);
    expect(loaded.blockedHashes, isEmpty);
    expect(loaded.cursor, 0);
    expect(loaded.lastSyncAtMs, isNull);
  });

  test('valid round-trip exact, per-account identity intact', () async {
    await store.save('user-a', sample());
    await store.save(
      'user-b',
      SyncPersistedState(blockedHashes: {'i2': 'h2'}, cursor: 7),
    );
    final a = await store.load('user-a');
    expect(a.blockedHashes, {'item1': 'hash1'});
    expect(a.cursor, 42);
    expect(a.lastSyncAtMs, 123456);
    await store.clear('user-a');
    final cleared = await store.load('user-a');
    expect(cleared.cursor, 0);
    expect(cleared.blockedHashes, isEmpty);
    final b = await store.load('user-b');
    expect(b.cursor, 7);
    expect(b.blockedHashes, {'i2': 'h2'});
  });
}
