import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeRemote extends CategoryRemote {
  int categoriesCalls = 0;
  @override
  Future<List<Map<String, dynamic>>> categoriesFor(
    String uid, {
    ProfileId? profileId,
  }) async {
    categoriesCalls++;
    return const [];
  }

  @override
  Future<List<Map<String, dynamic>>> assignmentsFor(
    String uid, {
    ProfileId? profileId,
  }) async => const [];
  @override
  Future<void> upsertCategory(Map<String, dynamic> row) async {}
  @override
  Future<void> addAssignment(Map<String, dynamic> row) async {}
}

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('category145');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  CategoryStore store(_FakeRemote r) =>
      CategoryStore(remote: r, currentUserId: () => 'u1');

  test('foreign typed library_sync_meta fails closed, zero writes', () async {
    await Hive.openBox<dynamic>(CategoryStore.boxName);
    final foreign = await Hive.openBox<String>(CategoryStore.syncMetaBox);
    await foreign.put('k', 'v');
    final s = store(_FakeRemote());
    expect(await s.seedCloudIfNeeded(), isTrue);
    await s.pullFromCloudIfStale();
    await s.clearLocal();
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('mistyped last pull is stale, never throws', () async {
    await Hive.openBox<dynamic>(CategoryStore.boxName);
    final meta = await Hive.openBox<dynamic>(CategoryStore.syncMetaBox);
    await meta.put('categories_lastPullMs', 'bogus');
    await meta.put('categories_seeded_u1_c5', true);
    final remote = _FakeRemote();
    await store(remote).pullFromCloudIfStale();
    expect(remote.categoriesCalls, 1);
    expect(meta.get('categories_lastPullMs'), isA<int>());
  });

  test('Object library_sync_meta flag read, last pull deleted', () async {
    await Hive.openBox<dynamic>(CategoryStore.boxName);
    final meta = await Hive.openBox<Object>(CategoryStore.syncMetaBox);
    await meta.put('categories_seeded_u1_c5', true);
    await meta.put('categories_lastPullMs', 123);
    final remote = _FakeRemote();
    final s = store(remote);
    expect(await s.seedCloudIfNeeded(), isTrue);
    expect(remote.categoriesCalls, 0);
    await s.clearLocal();
    expect(meta.containsKey('categories_lastPullMs'), isFalse);
    expect(meta.get('categories_seeded_u1_c5'), isTrue);
  });
}
