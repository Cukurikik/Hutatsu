import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Remote implements CategoryRemote {
  int categoriesCalls = 0;
  @override
  Future<List<Map<String, dynamic>>> categoriesFor(String uid,
      {ProfileId? profileId}) async {
    categoriesCalls++;
    return [];
  }

  @override
  Future<List<Map<String, dynamic>>> assignmentsFor(String uid,
          {ProfileId? profileId}) async =>
      [];
  @override
  Future<void> upsertCategory(Map<String, dynamic> row) async {}
  @override
  Future<void> deleteCategory(String uid, EntityId id,
      {ProfileId? profileId}) async {}
  @override
  Future<void> addAssignment(Map<String, dynamic> row) async {}
  @override
  Future<void> removeAssignment(String uid, SourceId sourceId, ItemId itemId,
      CategoryId categoryId,
      {ProfileId? profileId}) async {}
}

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('catmeta211');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  CategoryStore store(_Remote r) =>
      CategoryStore(remote: r, currentUserId: () => 'user');

  test('foreign typed sync meta fails closed, zero writes', () async {
    await Hive.openBox<dynamic>(CategoryStore.boxName);
    final foreign = await Hive.openBox<String>(CategoryStore.syncMetaBox);
    await foreign.put('k', 'v');
    final remote = _Remote();
    final s = store(remote);
    expect(await s.seedCloudIfNeeded(), isTrue);
    await s.pullFromCloudIfStale();
    await s.clearLocal();
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('closed sync meta seed opens safely, clear never throws', () async {
    final remote = _Remote();
    final s = store(remote);
    await s.clearLocal();
    expect(Hive.isBoxOpen(CategoryStore.syncMetaBox), isFalse);
    expect(await s.seedCloudIfNeeded(), isTrue);
    expect(await s.seedCloudIfNeeded(), isTrue);
    expect(remote.categoriesCalls, 1);
  });

  test('mistyped last pull defaults then overwritten by pull', () async {
    await Hive.openBox<dynamic>(CategoryStore.boxName);
    final meta = await Hive.openBox<dynamic>(CategoryStore.syncMetaBox);
    await meta.put('categories_lastPullMs', 'bukan-int');
    final remote = _Remote();
    final s = store(remote);
    await s.pullFromCloudIfStale();
    expect(meta.get('categories_lastPullMs'), isA<int>());
  });

  test('Object sync meta seed flag and clear persist', () async {
    await Hive.openBox<Object>(CategoryStore.boxName);
    final meta = await Hive.openBox<Object>(CategoryStore.syncMetaBox);
    await meta.put('categories_lastPullMs', 123);
    await meta.put('my_list_last_pull', 789);
    final remote = _Remote();
    final s = store(remote);
    expect(await s.seedCloudIfNeeded(), isTrue);
    expect(await s.seedCloudIfNeeded(), isTrue);
    expect(remote.categoriesCalls, 1);
    await s.clearLocal();
    expect(meta.get('categories_lastPullMs'), isNull);
    expect(meta.get('my_list_last_pull'), 789);
  });

  test('Object? sync meta fresh pull throttles', () async {
    await Hive.openBox<Object?>(CategoryStore.boxName);
    final meta = await Hive.openBox<Object?>(CategoryStore.syncMetaBox);
    await meta.put('categories_lastPullMs',
        DateTime.now().millisecondsSinceEpoch);
    final remote = _Remote();
    final s = store(remote);
    await s.pullFromCloudIfStale();
    expect(remote.categoriesCalls, 0);
  });
}
