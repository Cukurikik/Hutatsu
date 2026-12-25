import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';

/// Siklus118 durian: antrean alert native yang rusak tipenya
/// (episode/at bukan num) harus dilewati per item sesuai janji
/// recordFromJson, bukan melempar dan membatalkan sisa antrean.
void main() {
  late Directory dir;
  late AnnouncementStore store;
  late SubscriptionStore subs;
  late EpisodeAlertLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('episode-alerts-118');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    await SubscriptionStore.init();
    store = AnnouncementStore();
    subs = SubscriptionStore();
    log = EpisodeAlertLog(store);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('episode bertipe string/bool/list/map dilewati, sah sesudahnya '
      'tetap tercatat', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"Bad","episode":"5"},'
      '{"apiName":"A","url":"https://a.test/1","title":"Bad","episode":true},'
      '{"apiName":"A","url":"https://a.test/1","title":"Bad","episode":[5]},'
      '{"apiName":"A","url":"https://a.test/1","title":"Bad","episode":{"n":5}},'
      '{"apiName":"A","url":"https://a.test/1","title":"Ok","episode":4}]',
      subs,
    );
    expect(store.all().map((a) => a.body), ['Episode 4 is out']);
    expect(store.all().single.title, 'Ok');
  });

  test('at bertipe string/bool/list tidak membatalkan antrean', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"One","episode":1,'
      '"at":"1700000000000"},'
      '{"apiName":"A","url":"https://a.test/1","title":"Two","episode":2,'
      '"at":true},'
      '{"apiName":"A","url":"https://a.test/1","title":"Three","episode":3,'
      '"at":[1700000000000]},'
      '{"apiName":"A","url":"https://a.test/1","title":"Four","episode":4,'
      '"at":1700000000000}]',
      subs,
    );
    expect(
      store.all().map((a) => a.body).toSet(),
      {
        'Episode 1 is out',
        'Episode 2 is out',
        'Episode 3 is out',
        'Episode 4 is out',
      },
    );
  });

  test('nilai num sah dipertahankan persis (double episode + at)', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"Ok","episode":7.0,'
      '"at":1700000000000}]',
      subs,
    );
    final a = store.all().single;
    expect(a.body, 'Episode 7 is out');
    final when = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    final expectedDate = '${when.year.toString().padLeft(4, '0')}-'
        '${when.month.toString().padLeft(2, '0')}-'
        '${when.day.toString().padLeft(2, '0')}';
    expect(a.date, expectedDate);
  });
}
