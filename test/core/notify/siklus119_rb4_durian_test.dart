import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';

/// Siklus119 durian: antrean alert native yang apiName/url/title-nya
/// bukan string harus dilewati per item (api/url) atau jatuh ke judul
/// bawaan (title) sesuai janji recordFromJson, bukan tercatat sebagai
/// sumber/url/judul sampah hasil toString().
void main() {
  late Directory dir;
  late AnnouncementStore store;
  late SubscriptionStore subs;
  late EpisodeAlertLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('episode-alerts-119');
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

  test('apiName bukan string dilewati, sah sesudahnya tetap tercatat',
      () async {
    await log.recordFromJson(
      '[{"apiName":{"x":1},"url":"https://a.test/1","title":"Bad","episode":1},'
      '{"apiName":["A"],"url":"https://a.test/1","title":"Bad","episode":2},'
      '{"apiName":123,"url":"https://a.test/1","title":"Bad","episode":3},'
      '{"apiName":true,"url":"https://a.test/1","title":"Bad","episode":4},'
      '{"apiName":"A","url":"https://a.test/1","title":"Ok","episode":5}]',
      subs,
    );
    expect(store.all().map((a) => a.body), ['Episode 5 is out']);
    expect(store.all().single.title, 'Ok');
    expect(store.all().single.sourceId, 'cs:A');
  });

  test('url bukan string dilewati, sah sesudahnya tetap tercatat', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":{"href":"https://a.test/1"},"title":"Bad","episode":1},'
      '{"apiName":"A","url":["https://a.test/1"],"title":"Bad","episode":2},'
      '{"apiName":"A","url":123,"title":"Bad","episode":3},'
      '{"apiName":"A","url":true,"title":"Bad","episode":4},'
      '{"apiName":"A","url":"https://a.test/1","title":"Ok","episode":5}]',
      subs,
    );
    expect(store.all().map((a) => a.body), ['Episode 5 is out']);
    expect(store.all().single.showUrl, 'https://a.test/1');
  });

  test('title bukan string jatuh ke judul bawaan, bukan teks kurung',
      () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":{"t":"X"},"episode":1},'
      '{"apiName":"A","url":"https://a.test/1","title":["X"],"episode":2},'
      '{"apiName":"A","url":"https://a.test/1","title":123,"episode":3}]',
      subs,
    );
    expect(store.all().length, 3);
    expect(store.all().map((a) => a.title).toSet(), {'New episode'});
  });

  test('nilai string sah dipertahankan persis', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"Ok","episode":7}]',
      subs,
    );
    final a = store.all().single;
    expect(a.title, 'Ok');
    expect(a.sourceId, 'cs:A');
    expect(a.showUrl, 'https://a.test/1');
    expect(a.body, 'Episode 7 is out');
  });
}
