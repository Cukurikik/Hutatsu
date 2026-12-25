import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';

/// Siklus120 durian: antrean alert native yang apiName/url/title-nya
/// spasi-saja harus dilewati per item (api/url) atau jatuh ke judul
/// bawaan (title), bukan tercatat sebagai sumber/showUrl spasi atau
/// judul kosong visual; padding spasi di tepi dinormalisasi supaya
/// cocok dengan langganan.
void main() {
  late Directory dir;
  late AnnouncementStore store;
  late SubscriptionStore subs;
  late EpisodeAlertLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('episode-alerts-120');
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

  test('apiName spasi-saja dilewati, sah sesudahnya tetap tercatat',
      () async {
    await log.recordFromJson(
      '[{"apiName":" ","url":"https://a.test/1","title":"Bad","episode":1},'
      '{"apiName":"\\t\\n","url":"https://a.test/1","title":"Bad","episode":2},'
      '{"apiName":"A","url":"https://a.test/1","title":"Ok","episode":3}]',
      subs,
    );
    expect(store.all().map((a) => a.body), ['Episode 3 is out']);
    expect(store.all().single.sourceId, 'cs:A');
  });

  test('url spasi-saja dilewati, sah sesudahnya tetap tercatat', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"  ","title":"Bad","episode":1},'
      '{"apiName":"A","url":"https://a.test/1","title":"Ok","episode":2}]',
      subs,
    );
    expect(store.all().map((a) => a.body), ['Episode 2 is out']);
    expect(store.all().single.showUrl, 'https://a.test/1');
  });

  test('title spasi-saja jatuh ke judul bawaan', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"   ","episode":1}]',
      subs,
    );
    expect(store.all().single.title, 'New episode');
  });

  test('padding tepi dinormalisasi, spasi internal dipertahankan',
      () async {
    await log.recordFromJson(
      '[{"apiName":" A B ","url":" https://a.test/1 ",'
      '"title":" Ok Show ","episode":7}]',
      subs,
    );
    final a = store.all().single;
    expect(a.title, 'Ok Show');
    expect(a.sourceId, 'cs:A B');
    expect(a.showUrl, 'https://a.test/1');
    expect(a.body, 'Episode 7 is out');
  });
}
