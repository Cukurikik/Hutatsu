// Siklus136 RB4 durian: EpisodeAlertLog.record must sanitize the
// untrusted source title like InboxLog does for download rows.
// A whitespace/control-only title stored blank instead of the
// New episode/chapter fallback, and inner newline/control/bidi
// characters were stored raw, disguising the inbox row.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late AnnouncementStore store;
  late EpisodeAlertLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus136');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    store = AnnouncementStore();
    log = EpisodeAlertLog(store);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<String> titleOf(String title, {ContentMode mode = ContentMode.anime, int number = 1}) async {
    await log.record(
      sourceId: SourceId('ani:1'),
      url: WebUrl('https://s.test/$number'),
      title: title,
      number: number,
      mode: mode,
    );
    return store.all().firstWhere((a) => a.body.contains(' $number ')).title;
  }

  test('whitespace/control-only title falls back, bidi/newline stripped', () async {
    expect(await titleOf('   '), 'New episode');
  });

  test('inner control and bidi characters do not disguise the row', () async {
    expect(await titleOf('A\u202eB\nC', number: 2), 'A B C');
  });

  test('valid title kept exactly', () async {
    expect(await titleOf('A Show: Season 2!', number: 3), 'A Show: Season 2!');
  });

  test('zero-width-only reading title falls back to New chapter', () async {
    expect(
      await titleOf('\u200b', mode: ContentMode.manga, number: 4),
      'New chapter',
    );
  });
}
