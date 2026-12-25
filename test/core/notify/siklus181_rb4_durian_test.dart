// Siklus181 durian: an episode alert id is minted as
// ep:<sourceId>|<url>|<number>, so a long show URL makes a
// legitimately long id (the push side round-trips it whole
// as ref_id). cleanRow capped restored ids at the feed cap
// (128), so the same alert was rejected on restore: lost on
// the other device and in a backup, retried forever. Stored
// ids get their own ceiling; the public feed cap is unchanged
// and identity is still never truncated.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';

void main() {
  late Directory dir;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus181_durian');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    feed = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('long episode id restores exact as a real episode alert', () async {
    final id = 'ep:ani:1|https://s.test/?data=${'x' * 800}|4';
    final added = await feed.restoreRow({
      'id': id,
      'title': 'Show',
      'body': 'Episode 4 is out',
      'type': 'episode',
      'sourceId': 'ani:1',
      'showUrl': 'https://s.test/1',
      'seen': false,
      'receivedAt': 1767225600000,
    });
    expect(added, isTrue);
    final a = feed.all().single;
    expect(a.id, id);
    expect(a.isEpisodeAlert, isTrue);
  });

  test('unbounded junk id still rejected, feed cap unchanged', () async {
    final added = await feed.restoreRow({
      'id': 'x' * 5000,
      'title': 'Junk',
      'body': 'Body',
      'type': 'info',
      'seen': false,
      'receivedAt': 1767225600000,
    });
    expect(added, isFalse);
    expect(feed.all(), isEmpty);
    expect(
      Announcement.fromJson({'id': 'x' * 129, 'title': 'T'}),
      isNull,
    );
  });
}
