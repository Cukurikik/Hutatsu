// Siklus184 durian: putBack (Undo) stored the raw row
// unchecked, the one write path that skipped cleanRow.
// A junk row from a hand-edited/legacy box that was
// removed and undone came back verbatim: a mode outside
// ContentMode, credential image headers _cleanHeaders
// bans, non-web action/image URLs, unknown extra keys,
// uncapped title/body, a mistyped stamp and an oversized
// id -- and rows() then exported it to backup/sync.
// putBack now stores the cleanRow shape restoreRow uses;
// sane rows keep their fields exactly.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus184_durian');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    feed = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('putBack cleans a junk row instead of storing it raw', () async {
    await feed.putBack({
      'id': 'n-junk',
      'title': 'J' * 500,
      'body': 'B' * 5000,
      'type': 'bogus',
      'actionUrl': 'javascript:alert(1)',
      'imageUrl': 'file:///etc/passwd',
      'mode': 'junkmode',
      'imageHeaders': {
        'Authorization': 'Bearer secret',
        'Cookie': 'session=secret',
        'Referer': 'https://example.com/',
      },
      'seen': 'yes',
      'receivedAt': 'kemarin',
      'evil': 'extra',
    });
    final stored = feed.rows().single;
    expect(stored.containsKey('evil'), isFalse);
    expect(stored.containsKey('mode'), isFalse);
    expect(stored['imageHeaders'], {'Referer': 'https://example.com/'});
    expect(stored['actionUrl'], isNull);
    expect(stored['imageUrl'], isNull);
    expect(stored['type'], 'info');
    expect((stored['title'] as String).length,
        AnnouncementCaps.maxTitleLength);
    expect(
        (stored['body'] as String).length, AnnouncementCaps.maxBodyLength);
    expect(stored['seen'], isFalse);
    expect(stored['receivedAt'], 0);
    expect(feed.all().single.id.value, 'n-junk');
  });

  test('putBack keeps a sane episode row and forgets the deletion',
      () async {
    await feed.saveNew(
      const Announcement(
        id: EntityId('ep:src|https://example.com/show|3'),
        title: 'Episode 3',
        body: 'Baru',
        type: 'episode',
        sourceId: SourceId('src'),
        showUrl: ShowUrl('https://example.com/show'),
        mode: 'anime',
        imageHeaders: {'Referer': 'https://example.com/'},
        profileId: 'prof-1',
        localOnly: true,
      ),
      1767225600000,
    );
    await feed.markSeen(const EntityId('ep:src|https://example.com/show|3'));
    final raw =
        await feed.remove(const EntityId('ep:src|https://example.com/show|3'));
    expect(feed.isDeleted(const EntityId('ep:src|https://example.com/show|3')),
        isTrue);
    await feed.putBack(raw!);
    expect(feed.isDeleted(const EntityId('ep:src|https://example.com/show|3')),
        isFalse);
    final back = feed.all().single;
    expect(back.title, 'Episode 3');
    expect(back.type, 'episode');
    expect(back.mode, 'anime');
    expect(back.sourceId?.value, 'src');
    expect(back.showUrl?.value, 'https://example.com/show');
    expect(back.imageHeaders, {'Referer': 'https://example.com/'});
    expect(back.profileId, 'prof-1');
    expect(back.localOnly, isTrue);
    expect(back.seen, isTrue);
    expect(feed.rows().single['receivedAt'], 1767225600000);
  });

  test('putBack rejects an oversized or blank id, tombstone stays',
      () async {
    final big = 'x' * (AnnouncementCaps.maxStoredIdLength + 1);
    await feed.putBack({'id': big, 'title': 'Besar', 'body': 'B'});
    await feed.putBack({'id': '   ', 'title': 'Kosong', 'body': 'B'});
    expect(feed.all(), isEmpty);
    expect(feed.rows(), isEmpty);
  });
}
