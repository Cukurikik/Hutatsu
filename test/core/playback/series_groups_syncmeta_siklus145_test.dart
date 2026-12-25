import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeRemote extends SeriesGroupRemote {
  int groupsCalls = 0;
  @override
  Future<List<Map<String, dynamic>>> groupsFor(String uid) async {
    groupsCalls++;
    return const [];
  }

  @override
  Future<void> upsertGroup(Map<String, dynamic> row) async {}
  @override
  Future<void> deleteGroup(String uid, EntityId id) async {}
}

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('series145');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  SeriesGroupStore store(_FakeRemote r) =>
      SeriesGroupStore(remote: r, currentUserId: () => 'u1');

  test('foreign typed library_sync_meta fails closed, zero writes', () async {
    await Hive.openBox<dynamic>(SeriesGroupStore.boxName);
    final foreign =
        await Hive.openBox<String>(SeriesGroupStore.syncMetaBox);
    await foreign.put('k', 'v');
    final remote = _FakeRemote();
    final s = store(remote);
    expect(await s.seedCloudIfNeeded(), isTrue);
    await s.pullFromCloudIfStale();
    await s.clearLocal();
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('mistyped last pull is stale, never throws', () async {
    await Hive.openBox<dynamic>(SeriesGroupStore.boxName);
    final meta = await Hive.openBox<dynamic>(SeriesGroupStore.syncMetaBox);
    await meta.put('series_groups_last_pull', 'bogus');
    await meta.put('series_groups_seeded_c5_u1', true);
    final remote = _FakeRemote();
    await store(remote).pullFromCloudIfStale();
    expect(remote.groupsCalls, 1);
    expect(meta.get('series_groups_last_pull'), isA<int>());
  });

  test('Object library_sync_meta flag read, last pull deleted', () async {
    await Hive.openBox<dynamic>(SeriesGroupStore.boxName);
    final meta = await Hive.openBox<Object>(SeriesGroupStore.syncMetaBox);
    await meta.put('series_groups_seeded_c5_u1', true);
    await meta.put('series_groups_last_pull', 123);
    final remote = _FakeRemote();
    final s = store(remote);
    expect(await s.seedCloudIfNeeded(), isTrue);
    expect(remote.groupsCalls, 0);
    await s.clearLocal();
    expect(meta.containsKey('series_groups_last_pull'), isFalse);
    expect(meta.get('series_groups_seeded_c5_u1'), isTrue);
  });
}
