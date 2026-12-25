// Siklus159 durian: recordFromJson reads the subscription
// store unguarded inside the per-item loop, so a store read
// that throws (Hive box not open yet, corrupt row fromMap
// cannot parse) escapes after the native queue was already
// drained by takePendingAlerts — every queued alert is lost
// for good, even though the sub == null fallback (queue
// title, anime mode) already exists in the same file. A
// broken lookup must degrade to that fallback per item,
// exactly like the siklus157/158 store reads.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _BrokenStore extends SubscriptionStore {
  @override
  List<Subscription> all() =>
      throw StateError('subscription box not open');
}

class _FixedStore extends SubscriptionStore {
  @override
  List<Subscription> all() => [
        Subscription(
          sourceId: SourceId('cs:api'),
          url: WebUrl('https://ok.test/1'),
          title: 'Real Title',
          cover: ImageUrl('https://ok.test/c.jpg'),
          lastCount: 3,
          mode: ContentMode.manga,
        ),
      ];
}

void main() {
  late Directory dir;
  late AnnouncementStore store;
  late EpisodeAlertLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus159');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    store = AnnouncementStore();
    log = EpisodeAlertLog(store);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('a throwing store lookup still records every queued alert',
      () async {
    await log.recordFromJson(
      '[{"apiName":"api","url":"https://ok.test/1","title":"Queued One","episode":4},'
      '{"apiName":"api","url":"https://ok.test/2","title":"Queued Two","episode":7}]',
      _BrokenStore(),
    );

    final titles = store.all().map((a) => a.title).toSet();
    expect(titles, {'Queued One', 'Queued Two'});
    expect(store.all().every((a) => a.body.contains('Episode')), isTrue);
  });

  test('a valid store lookup is preserved exactly', () async {
    await log.recordFromJson(
      '[{"apiName":"api","url":"https://ok.test/1","title":"Queued","episode":4}]',
      _FixedStore(),
    );

    final a = store.all().single;
    expect(a.title, 'Real Title');
    expect(a.body, 'Chapter 4 is out');
    expect(a.imageUrl, 'https://ok.test/c.jpg');
  });

  test('malformed queue json with a broken store records nothing',
      () async {
    await log.recordFromJson('not json', _BrokenStore());
    await log.recordFromJson('{"a":1}', _BrokenStore());
    expect(store.all(), isEmpty);
  });
}
