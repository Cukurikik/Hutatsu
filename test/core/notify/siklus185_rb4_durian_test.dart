// Siklus185 durian: mode was the one field fromMap and
// saveNew passed through unchecked. cleanRow (restore and
// Undo) and the notify_sync push side already keep only
// exact ContentMode names, so a junk or oversized mode in
// a legacy/hand-edited row, or from a direct caller, was
// read by all(), re-stored via toMap/saveNew and exported
// by rows() to backup/sync, then silently dropped on
// restore -- never converging. Exact names keep exactly.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus185_durian');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    feed = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('fromMap drops a non-whitelist mode, keeps exact names', () {
    Announcement read(Object? mode) => Announcement.fromMap({
          'id': 'n-1',
          'title': 'T',
          'body': 'B',
          'type': 'episode',
          'mode': mode,
        });
    expect(read('junkmode').mode, isNull);
    expect(read('ANIME').mode, isNull);
    expect(read(' anime ').mode, isNull);
    expect(read('x' * 100000).mode, isNull);
    expect(read(42).mode, isNull);
    expect(read('anime').mode, 'anime');
    expect(read('manga').mode, 'manga');
    expect(read('novel').mode, 'novel');
    expect(read(null).mode, isNull);
  });

  test('saveNew stores no junk mode, sane mode kept', () async {
    await feed.saveNew(
      Announcement(
        id: EntityId('n-junk'),
        title: 'T',
        body: 'B',
        type: 'episode',
        mode: 'junkmode',
      ),
      1000,
    );
    await feed.saveNew(
      Announcement(
        id: EntityId('n-ok'),
        title: 'T',
        body: 'B',
        type: 'episode',
        mode: 'manga',
      ),
      2000,
    );
    final rows = {for (final r in feed.rows()) r['id']: r};
    expect(rows['n-junk']!.containsKey('mode'), isFalse);
    expect(rows['n-ok']!['mode'], 'manga');
    expect(feed.all().firstWhere((a) => a.id == 'n-junk').mode, isNull);
  });
}
