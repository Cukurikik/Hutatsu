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
    dir = await Directory.systemTemp.createTemp('announce146');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed announcements fails closed, zero writes', () async {
    final foreign =
        await Hive.openBox<String>(AnnouncementStore.boxName);
    await foreign.put('k', 'v');
    final store = AnnouncementStore();
    expect(store.has(EntityId('x')), isFalse);
    expect(store.isDeleted(EntityId('x')), isFalse);
    expect(store.all(), isEmpty);
    expect(store.unseenCount(), 0);
    await store.saveNew(_a('x'), 1);
    await store.discard(EntityId('x'));
    expect(await store.remove(EntityId('x')), isNull);
    await store.markSeen(EntityId('x'));
    await store.clearLocal();
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('closed announcements fails closed, never throws', () async {
    final store = AnnouncementStore();
    expect(store.has(EntityId('x')), isFalse);
    expect(store.all(), isEmpty);
    expect(store.unseenCount(), 0);
    await store.saveNew(_a('x'), 1);
    await store.clearLocal();
  });

  test('Object announcements save, read, mark seen, remove', () async {
    await Hive.openBox<Object>(AnnouncementStore.boxName);
    final store = AnnouncementStore();
    await store.saveNew(_a('x'), 1);
    expect(store.has(EntityId('x')), isTrue);
    expect(store.all().map((a) => a.id), [EntityId('x')]);
    expect(store.unseenCount(), 1);
    await store.markSeen(EntityId('x'));
    expect(store.unseenCount(), 0);
    await store.remove(EntityId('x'));
    expect(store.all(), isEmpty);
    expect(store.isDeleted(EntityId('x')), isTrue);
  });
}
