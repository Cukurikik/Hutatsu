// Siklus186 durian: sourceId/showUrl were the identity
// fields saveNew passed through unchecked. fromMap,
// cleanRow (restore and Undo) and the notify_sync push
// side already run them through the identity cleaner,
// so a junk identity from a direct caller (oversized,
// blank, whitespace/control) was stored, exported by
// rows() to backup/sync, then silently dropped on
// restore -- never converging, episode tap broken.
// Sane identities keep their exact form.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus186_durian');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    feed = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Announcement ep(String id, {String? sourceId, String? showUrl}) =>
      Announcement(
        id: EntityId(id),
        title: 'T',
        body: 'B',
        type: 'episode',
        sourceId: SourceId.fromNullable(sourceId),
        showUrl: ShowUrl.fromNullable(showUrl),
        mode: 'anime',
      );

  test('saveNew stores no junk sourceId/showUrl', () async {
    await feed.saveNew(ep('n-big', sourceId: 's' * 129, showUrl: 'u' * 2049), 1000);
    await feed.saveNew(ep('n-blank', sourceId: '   ', showUrl: '  '), 2000);
    await feed.saveNew(
        ep('n-ctl', sourceId: 'cs:a\u0001b', showUrl: 'show url'), 3000);
    final rows = {for (final r in feed.rows()) r['id']: r};
    for (final id in ['n-big', 'n-blank', 'n-ctl']) {
      expect(rows[id]!.containsKey('sourceId'), isFalse, reason: id);
      expect(rows[id]!.containsKey('showUrl'), isFalse, reason: id);
      final read = feed.all().firstWhere((a) => a.id == id);
      expect(read.sourceId, isNull, reason: id);
      expect(read.showUrl, isNull, reason: id);
      expect(read.isEpisodeAlert, isFalse, reason: id);
    }
  });

  test('saveNew keeps sane sourceId/showUrl exactly', () async {
    await feed.saveNew(
        ep('n-ok', sourceId: 'cs:A B', showUrl: 'hutatsu://show/1'), 1000);
    await feed.saveNew(
        ep('n-max', sourceId: 's' * 128, showUrl: 'u' * 2048), 2000);
    final rows = {for (final r in feed.rows()) r['id']: r};
    expect(rows['n-ok']!['sourceId'], 'cs:A B');
    expect(rows['n-ok']!['showUrl'], 'hutatsu://show/1');
    expect(rows['n-max']!['sourceId'], 's' * 128);
    expect(rows['n-max']!['showUrl'], 'u' * 2048);
    expect(feed.all().firstWhere((a) => a.id == 'n-ok').isEpisodeAlert, isTrue);
  });
}
