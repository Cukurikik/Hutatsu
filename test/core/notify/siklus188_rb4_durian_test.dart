// Siklus188 durian: AnnouncementStore._box was a plain
// Hive.box(boxName) with no guard. If the 'announcements'
// box was already open as a foreign scalar/List/Map box
// (another path, backup, test), init() never reopened it
// and every inbox method threw on put/get instead of
// being inert; a closed box made Hive.box throw outright.
// Foreign/closed must be inert zero-write, foreign box
// left intact; a sane dynamic box works exactly as before.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus188_durian');
    Hive.init(dir.path);
    feed = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Announcement a(String id) => Announcement(
        id: EntityId(id),
        title: 'T',
        body: 'B',
      );

  test('foreign scalar box is inert, left intact', () async {
    final foreign =
        await Hive.openBox<String>(AnnouncementStore.boxName);
    await foreign.put('other', 'keep');
    await AnnouncementStore.init();
    expect(feed.has(EntityId('n1')), isFalse);
    expect(feed.all(), isEmpty);
    expect(feed.rows(), isEmpty);
    expect(feed.unseenCount(), 0);
    await feed.saveNew(a('n1'), 1000);
    await feed.markSeen(EntityId('n1'));
    await feed.markAllSeen();
    await feed.discard(EntityId('n1'));
    await feed.clearLocal();
    expect(feed.has(EntityId('n1')), isFalse);
    expect(foreign.get('other'), 'keep');
    expect(foreign.length, 1);
  });

  test('closed box is inert, sane dynamic box still works',
      () async {
    expect(feed.has(EntityId('n1')), isFalse);
    expect(feed.all(), isEmpty);
    await feed.saveNew(a('n1'), 1000);
    await feed.clearLocal();
    await AnnouncementStore.init();
    await feed.saveNew(a('n1'), 1000);
    expect(feed.has(EntityId('n1')), isTrue);
    expect(feed.all().single.id, EntityId('n1'));
    expect(feed.unseenCount(), 1);
    await feed.markSeen(EntityId('n1'));
    expect(feed.unseenCount(), 0);
  });
}
