// Siklus189 durian: tombstone junk in the announcements
// box (a hand-edited/legacy List whose first element is
// a blank, control-char or oversized String, or a
// duplicate) was exported verbatim by deletedIds() /
// deletions() into backup + sync, and applyDeleted /
// applyDeletedAt accepted the same junk ids and wrote
// junk tombstones on the receiving device, so junk
// propagated. Junk tombstone ids must fail closed
// (never exported, never written); sane ids, including
// long episode ids, keep their exact form.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus189_durian');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    feed = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('junk tombstones are never exported, sane kept once',
      () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put('deleted:blank', ['  ', 111]);
    await box.put('deleted:ctrl', ['ab', 111]);
    await box.put('deleted:big', ['x' * 5000, 111]);
    await box.put('deleted:n-ok', ['n-ok', 1767225600000]);
    await box.put('deleted:n-neg', ['n-neg', -5]);
    await box.put('deleted:n-dup', ['n-dup', 222]);
    await box.put('junkkey', ['n-dup', 999]);
    final ids = feed.deletedIds().map((e) => e.value).toList()
      ..sort();
    expect(ids, ['n-dup', 'n-neg', 'n-ok']);
    final byId = {for (final d in feed.deletions()) d.id.value: d.at};
    expect(byId, {'n-ok': 1767225600000, 'n-neg': 0, 'n-dup': 222});
  });

  test('applyDeleted junk writes nothing, sane still works',
      () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await feed.applyDeleted(EntityId('  '));
    await feed.applyDeleted(EntityId('ab'));
    await feed.applyDeletedAt(EntityId('x' * 5000), 111);
    expect(box.length, 0);
    await feed.applyDeleted(EntityId(' n-trim '));
    expect(feed.isDeleted(EntityId('n-trim')), isTrue);
    final longId = 'ep:${'y' * 3000}';
    await feed.applyDeletedAt(EntityId(longId), 1767225600000);
    expect(feed.isDeleted(EntityId(longId)), isTrue);
    expect(feed.deletedIds().map((e) => e.value).toSet(),
        {'n-trim', longId});
  });
}
