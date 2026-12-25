import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/series_groups.dart';

class _FakeRemote extends SeriesGroupRemote {
  final List<Map<String, dynamic>> rows = [];
  int upserts = 0;
  @override
  Future<List<Map<String, dynamic>>> groupsFor(String uid) async => rows;
  @override
  Future<void> upsertGroup(Map<String, dynamic> row) async {
    upserts++;
    rows.add(row);
  }
}

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('series212');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(SeriesGroupStore.boxName);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  SeriesGroupStore store(_FakeRemote r, {String? uid = 'user'}) =>
      SeriesGroupStore(remote: r, currentUserId: () => uid);

  test('foreign typed meta box fails closed, zero writes', () async {
    final foreign =
        await Hive.openBox<String>(SeriesGroupStore.syncMetaBox);
    await foreign.put('k', 'v');
    final r = _FakeRemote();
    final s = store(r);
    await s.create('Fate');
    expect(await s.seedCloudIfNeeded(), isTrue);
    await s.pullFromCloudIfStale();
    await s.clearLocal();
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('mistyped lastPull defaults then overwritten by pull', () async {
    final meta = await Hive.openBox<dynamic>(SeriesGroupStore.syncMetaBox);
    await meta.put('series_groups_last_pull', 'bukan-int');
    final r = _FakeRemote();
    final s = store(r);
    await s.pullFromCloudIfStale();
    expect(meta.get('series_groups_last_pull'), isA<int>());
  });

  test('Object meta box seed flag and clear persist, other keys intact',
      () async {
    final meta = await Hive.openBox<Object>(SeriesGroupStore.syncMetaBox);
    await meta.put('lain', 'utuh');
    final r = _FakeRemote();
    final s = store(r);
    await s.create('Fate');
    expect(await s.seedCloudIfNeeded(), isTrue);
    expect(meta.get('series_groups_seeded_c5_user'), isTrue);
    final upsertsAfterSeed = r.upserts;
    expect(await s.seedCloudIfNeeded(), isTrue);
    expect(r.upserts, upsertsAfterSeed);
    await s.pullFromCloud();
    expect(meta.get('series_groups_last_pull'), isA<int>());
    await s.clearLocal();
    expect(meta.containsKey('series_groups_last_pull'), isFalse);
    expect(meta.get('lain'), 'utuh');
    expect(s.all(), isEmpty);
  });

  test('Object? meta box identity gate stays separate', () async {
    final meta = await Hive.openBox<Object?>(SeriesGroupStore.syncMetaBox);
    final r = _FakeRemote();
    expect(await store(r, uid: null).seedCloudIfNeeded(), isFalse);
    expect(meta.length, 0);
    expect(await store(r).seedCloudIfNeeded(), isTrue);
    expect(meta.get('series_groups_seeded_c5_user'), isTrue);
  });
}
