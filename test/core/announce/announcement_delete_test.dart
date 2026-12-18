import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Deleting a notification must stick: the feed is fetched again on every launch
/// and a push can be recorded twice, and both only ever call `has` / `saveNew`.
Announcement _a(EntityId id) => Announcement(id: EntityId(id), title: 'T $id', body: 'B');

void main() {
  late Directory dir;
  late AnnouncementStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('announce-delete');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    store = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test(
    'remove deletes the item and it stays gone when the feed returns it',
    () async {
      await store.saveNew(_a(EntityId('x')), 1);
      expect(store.all().map((a) => a.id), ['x']);

      await store.remove(EntityId('x'));
      expect(store.all(), isEmpty);
      expect(store.isDeleted(EntityId('x')), isTrue);
      // What the feed and push code ask before adding anything.
      expect(store.has(EntityId('x')), isTrue);
      await store.saveNew(_a(EntityId('x')), 2); // the next launch fetches it again
      expect(store.all(), isEmpty, reason: 'must not come back');
    },
  );

  test(
    'a deleted item does not count as unseen and is not in the list',
    () async {
      await store.saveNew(_a(EntityId('a')), 1);
      await store.saveNew(_a(EntityId('b')), 2);
      expect(store.unseenCount(), 2);
      await store.remove(EntityId('a'));
      expect(
        store.unseenCount(),
        1,
        reason: 'the deletion record is not an item',
      );
      await store.markAllSeen();
      expect(store.unseenCount(), 0);
      expect(store.all().map((a) => a.id), ['b']);
    },
  );

  test('undo brings the item back exactly, and forgets the deletion', () async {
    await store.saveNew(_a(EntityId('x')), 7);
    await store.markSeen(EntityId('x'));
    final raw = await store.remove(EntityId('x'));
    expect(raw, isNotNull);

    await store.putBack(raw!);
    expect(store.isDeleted(EntityId('x')), isFalse);
    expect(store.all().single.id, 'x');
    expect(store.isUnseen(EntityId('x')), isFalse, reason: 'seen state is kept');
  });

  test(
    'clear all removes everything, keeps it removed, and undoes together',
    () async {
      for (var i = 0; i < 5; i++) {
        await store.saveNew(_a(EntityId('n$i')), i);
      }
      final removed = await store.clearAll();
      expect(removed, hasLength(5));
      expect(store.all(), isEmpty);
      for (var i = 0; i < 5; i++) {
        await store.saveNew(_a(EntityId('n$i')), 99);
      }
      expect(store.all(), isEmpty, reason: 'a feed refresh brings none back');

      for (final r in removed) {
        await store.putBack(r);
      }
      expect(store.all(), hasLength(5));
    },
  );

  test('deleting one item leaves the rest alone', () async {
    await store.saveNew(_a(EntityId('keep')), 1);
    await store.saveNew(_a(EntityId('drop')), 2);
    await store.remove(EntityId('drop'));
    expect(store.all().map((a) => a.id), ['keep']);
    expect(store.isDeleted(EntityId('keep')), isFalse);
  });

  test('a very long id still works (the box key limit is 255 bytes)', () async {
    final id = 'push_${'x' * 400}';
    await store.saveNew(_a(EntityId(id)), 1);
    await store.remove(EntityId(id));
    expect(store.isDeleted(EntityId(id)), isTrue);
    await store.saveNew(_a(EntityId(id)), 2);
    expect(store.all(), isEmpty);
  });

  test('discard removes without tombstone, re-delivery records (M3)',
      () async {
    // A push write that landed after its gate closed is
    // discarded: gone from the list, but not user-deleted, so
    // a legitimate re-delivery can record it again.
    await store.saveNew(_a(EntityId('push_x')), 1);
    await store.discard(EntityId('push_x'));
    expect(store.all(), isEmpty);
    expect(store.isDeleted(EntityId('push_x')), isFalse);
    expect(store.has(EntityId('push_x')), isFalse);
    await store.saveNew(_a(EntityId('push_x')), 2);
    expect(store.all().map((a) => a.id), ['push_x']);
  });

  test('removing something that is not there is harmless', () async {
    expect(await store.remove(EntityId('ghost')), isNull);
    expect(store.isDeleted(EntityId('ghost')), isTrue, reason: 'and it stays blocked');
  });
}
