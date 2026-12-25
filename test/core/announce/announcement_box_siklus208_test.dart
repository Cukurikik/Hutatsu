import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Announcement _a(String id) =>
    Announcement(id: EntityId(id), title: 'T $id', body: 'B');

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('announce208');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('foreign typed box reads empty and writes are zero-write', () async {
    final foreign = await Hive.openBox<String>(AnnouncementStore.boxName);
    await foreign.put('x', 'asing');
    final store = AnnouncementStore();
    expect(store.all(), isEmpty);
    expect(store.has(EntityId('x')), isFalse);
    expect(store.isDeleted(EntityId('x')), isFalse);
    expect(store.unseenCount(), 0);
    await store.saveNew(_a('y'), 1);
    await store.markAllSeen();
    await store.clearLocal();
    expect(foreign.get('x'), 'asing');
    expect(foreign.length, 1);
  });

  test('Object? and Object boxes stay readable and writable', () async {
    final nullable = await Hive.openBox<Object?>(AnnouncementStore.boxName);
    final store = AnnouncementStore();
    await store.saveNew(_a('a'), 1);
    expect(store.all().map((e) => e.id), ['a']);
    expect(nullable.containsKey('a'), isTrue);
    await nullable.close();
    final object = await Hive.openBox<Object>(AnnouncementStore.boxName);
    expect(AnnouncementStore().all().map((e) => e.id), ['a']);
    await AnnouncementStore().saveNew(_a('b'), 2);
    expect(object.containsKey('b'), isTrue);
    expect(AnnouncementStore().unseenCount(), 2);
  });

  test('mistyped rows are ignored then lawful write persists', () async {
    final box = await Hive.openBox<dynamic>(AnnouncementStore.boxName);
    await box.put('rusak', 'bukan-map');
    await box.put('angka', 42);
    final store = AnnouncementStore();
    expect(store.all(), isEmpty);
    expect(store.unseenCount(), 0);
    await store.saveNew(_a('c'), 3);
    expect(store.all().map((e) => e.id), ['c']);
    await store.markSeen(EntityId('c'));
    expect(store.unseenCount(), 0);
    final removed = await store.remove(EntityId('c'));
    expect(removed, isNotNull);
    expect(store.isDeleted(EntityId('c')), isTrue);
    expect(box.get('rusak'), 'bukan-map');
  });

  test('closed box reads empty and writes do not throw', () async {
    final store = AnnouncementStore();
    expect(store.all(), isEmpty);
    expect(store.has(EntityId('x')), isFalse);
    await store.saveNew(_a('z'), 1);
    await store.discard(EntityId('z'));
    await store.clearLocal();
    expect(store.all(), isEmpty);
  });
}
