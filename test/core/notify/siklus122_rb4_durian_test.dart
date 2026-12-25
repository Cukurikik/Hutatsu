import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/time/clock.dart';

/// Siklus122 durian: episode antrean native yang tidak finite
/// tidak boleh melempar dan membatalkan sisa antrean, episode
/// pecahan tidak boleh terpotong jadi nomor episode lain, dan
/// episode raksasa tidak boleh jenuh jadi nomor absurd; semuanya
/// dilewati per item, episode bulat sah dipertahankan persis.
void main() {
  late Directory dir;
  late AnnouncementStore store;
  late SubscriptionStore subs;
  late EpisodeAlertLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('episode-alerts-122');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    await SubscriptionStore.init();
    store = AnnouncementStore();
    subs = SubscriptionStore();
    log = EpisodeAlertLog(store, clock: FakeClock(DateTime(2026, 12, 24, 12)));
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('episode tidak finite tidak membatalkan antrean', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"Bad","episode":1e999},'
      '{"apiName":"A","url":"https://a.test/1","title":"Two","episode":2},'
      '{"apiName":"A","url":"https://a.test/1","title":"BadNeg","episode":-1e999},'
      '{"apiName":"A","url":"https://a.test/1","title":"Three","episode":3}]',
      subs,
    );
    expect(store.all().map((a) => a.body).toSet(),
        {'Episode 2 is out', 'Episode 3 is out'});
  });

  test('episode pecahan dilewati, episode asli tetap tercatat', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"Wrong","episode":7.9},'
      '{"apiName":"A","url":"https://a.test/1","title":"Half","episode":7.5},'
      '{"apiName":"A","url":"https://a.test/1","title":"Right","episode":7}]',
      subs,
    );
    expect(store.all().length, 1);
    expect(store.all().single.title, 'Right');
    expect(store.all().single.body, 'Episode 7 is out');
  });

  test('episode raksasa dilewati, batas atas dipertahankan', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"Huge","episode":1e30},'
      '{"apiName":"A","url":"https://a.test/1","title":"Over","episode":1000001},'
      '{"apiName":"A","url":"https://a.test/1","title":"Edge","episode":1000000}]',
      subs,
    );
    expect(store.all().map((a) => a.body).toSet(),
        {'Episode 1000000 is out'});
  });

  test('episode bulat sah dipertahankan persis', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"One","episode":1},'
      '{"apiName":"A","url":"https://a.test/1","title":"Eight","episode":8.0},'
      '{"apiName":"A","url":"https://a.test/1","title":"Long","episode":1234}]',
      subs,
    );
    expect(store.all().map((a) => a.body).toSet(), {
      'Episode 1 is out',
      'Episode 8 is out',
      'Episode 1234 is out',
    });
  });
}
