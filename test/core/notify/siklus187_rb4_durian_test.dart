// Siklus187 durian: saveNew was the one write path with
// no identity/title gate. restoreRow rejects a blank or
// oversized id and a blank title, fromJson rejects a
// blank id/title, and cleanRow trims id/title on
// restore/Undo -- so a direct caller storing a blank or
// oversized id, a blank title, or edge-spaced id/title
// exported a row via rows() that restore silently
// dropped or rewrote (never converging, blank inbox
// row, every blank id colliding on one key). A blank
// actionLabel/date was stored as '' while fromMap reads
// it back as null. Sane values keep their exact form.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus187_durian');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    feed = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Announcement a(String id,
          {String title = 'T', String? label, String? date}) =>
      Announcement(
        id: EntityId(id),
        title: title,
        body: 'B',
        actionLabel: label,
        date: date,
      );

  test('saveNew stores no blank/oversized id or blank title', () async {
    await feed.saveNew(a(''), 1000);
    await feed.saveNew(a('   '), 2000);
    await feed.saveNew(a('x' * 4097), 3000);
    await feed.saveNew(a('n-notitle', title: ''), 4000);
    await feed.saveNew(a('n-blanktitle', title: '   '), 5000);
    expect(feed.rows(), isEmpty);
    expect(feed.all(), isEmpty);
    expect(feed.has(EntityId('n-notitle')), isFalse);
  });

  test('saveNew trims id/title, blank label/date null, sane kept',
      () async {
    await feed.saveNew(a(' n-ok ', title: ' T ', label: '  ', date: ' '),
        1000);
    await feed.saveNew(
        a('n-max', label: ' Open ', date: ' 2026-01-01 '), 2000);
    await feed.saveNew(a('y' * 4096), 3000);
    final rows = {for (final r in feed.rows()) r['id']: r};
    expect(rows.keys, containsAll(['n-ok', 'n-max', 'y' * 4096]));
    expect(rows['n-ok']!['title'], 'T');
    expect(rows['n-ok']!['actionLabel'], isNull);
    expect(rows['n-ok']!['date'], isNull);
    expect(rows['n-max']!['actionLabel'], 'Open');
    expect(rows['n-max']!['date'], '2026-01-01');
    expect(feed.has(EntityId('n-ok')), isTrue);
  });
}
