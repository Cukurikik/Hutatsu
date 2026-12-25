// Siklus183 durian: a stored announcement row whose
// receivedAt is mistyped (String/bool from a hand-edited
// box, a legacy row, or an unchecked putBack) crashed
// all() and _pruneToCap on an `as num?` cast, taking
// the whole notifications list down with it, and a
// non-finite num crashed cleanRow on toInt(). The
// stamp now fails closed to 0; sane values are kept.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus183_durian');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    feed = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Map<String, dynamic> row(String id, Object? receivedAt) => {
        'id': id,
        'title': 'Judul $id',
        'body': 'Body',
        'type': 'info',
        'seen': false,
        'receivedAt': receivedAt,
      };

  test('mistyped receivedAt never crashes the list or saveNew', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put('n-str', row('n-str', 'kemarin'));
    await box.put('n-bool', row('n-bool', true));
    await box.put('n-ok', row('n-ok', 1767225600000));
    // Newest first: the sane stamp sorts ahead of the
    // fail-closed zeroes, and nothing throws.
    expect(feed.all().map((a) => a.id.value).toList(),
        ['n-ok', 'n-bool', 'n-str']);
    await feed.saveNew(
      const Announcement(id: EntityId('n-new'), title: 'Baru', body: 'Body'),
      1767225600001,
    );
    expect(feed.all().first.id.value, 'n-new');
    expect(feed.all().length, 4);
  });

  test('non-finite and mistyped stamps clean to zero, sane kept', () {
    expect(AnnouncementStore.cleanRow(row('a', double.nan))['receivedAt'], 0);
    expect(
        AnnouncementStore.cleanRow(row('b', double.infinity))['receivedAt'],
        0);
    expect(AnnouncementStore.cleanRow(row('c', '123'))['receivedAt'], 0);
    expect(AnnouncementStore.cleanRow(row('d', 42.9))['receivedAt'], 42);
    expect(AnnouncementStore.cleanRow(row('e', 1767225600000))['receivedAt'],
        1767225600000);
  });

  test('mistyped deletion stamp reads as zero, never throws', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put('deleted:n-x', ['n-x', 'kemarin']);
    await box.put('deleted:n-y', ['n-y', 1767225600000]);
    final byId = {for (final d in feed.deletions()) d.id.value: d.at};
    expect(byId, {'n-x': 0, 'n-y': 1767225600000});
  });
}
