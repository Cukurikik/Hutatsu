import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/series_groups.dart';

// Siklus107 RB2 lime: the shared 'library_sync_meta' box
// accessed from series_groups must fail closed when it is
// foreign-typed open or holds junk, instead of crashing
// seed/pull-stale/clearLocal (logout) with HiveError or a
// cast TypeError.
class _FakeRemote extends SeriesGroupRemote {
  List<Map<String, dynamic>> rows = [];
  int groupsCalls = 0;

  @override
  Future<List<Map<String, dynamic>>> groupsFor(String uid) async {
    groupsCalls++;
    return rows;
  }

  @override
  Future<void> upsertGroup(Map<String, dynamic> row) async {}

  @override
  Future<void> deleteGroup(String uid, String id) async {}
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('series107_test');
    Hive.init(tempDir.path);
    await Hive.openBox(SeriesGroupStore.boxName);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  SeriesGroupStore storeWith(_FakeRemote remote) => SeriesGroupStore(
        remote: remote,
        currentUserId: () => 'user-1',
      );

  test('foreign-typed meta box: seed jalan flag inert (siklus212), stale/clear inert, box intact',
      () async {
    final foreign = await Hive.openBox<int>(SeriesGroupStore.syncMetaBox);
    await foreign.put('keep', 7);
    final remote = _FakeRemote();
    final store = storeWith(remote);
    expect(await store.seedCloudIfNeeded(), isTrue);
    await store.pullFromCloudIfStale();
    await store.clearLocal();
    expect(remote.groupsCalls, greaterThan(0));
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
  });

  test('junk lastPull: treated as stale, pull runs and rewrites int',
      () async {
    final meta = await Hive.openBox(SeriesGroupStore.syncMetaBox);
    await meta.put('series_groups_seeded_c5_user-1', true);
    await meta.put('series_groups_last_pull', 'junk');
    final remote = _FakeRemote()
      ..rows = [
        {
          'id': 'g1',
          'title': 'A',
          'position': 0,
          'member_keys': ['a::1'],
          'cover_mode': 'auto',
          'cover_member_key': null,
        },
      ];
    final store = storeWith(remote);
    await store.pullFromCloudIfStale();
    expect(store.all().single.id, 'g1');
    expect(meta.get('series_groups_last_pull'), isA<int>());
  });

  test('closed meta box: clearLocal inert, no reopen', () async {
    final store = storeWith(_FakeRemote());
    await store.clearLocal();
    expect(Hive.isBoxOpen(SeriesGroupStore.syncMetaBox), isFalse);
  });

  test('normal meta: fresh lastPull skips pull, clear deletes stamp',
      () async {
    final meta = await Hive.openBox(SeriesGroupStore.syncMetaBox);
    await meta.put('series_groups_seeded_c5_user-1', true);
    await meta.put(
      'series_groups_last_pull',
      DateTime.now().millisecondsSinceEpoch,
    );
    final remote = _FakeRemote();
    final store = storeWith(remote);
    expect(await store.seedCloudIfNeeded(), isTrue);
    await store.pullFromCloudIfStale();
    expect(remote.groupsCalls, 0);
    await store.clearLocal();
    expect(meta.get('series_groups_last_pull'), isNull);
    expect(meta.get('series_groups_seeded_c5_user-1'), isTrue);
  });
}
