import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/time/clock.dart';

/// Siklus121 durian: antrean alert native yang at-nya di luar
/// rentang DateTime tidak boleh melempar dan membatalkan sisa
/// antrean, dan at nol/negatif/jauh masa depan tidak boleh
/// tercatat dengan tanggal absurd; semuanya jatuh ke waktu
/// sekarang per item, at sah dipertahankan persis.
void main() {
  late Directory dir;
  late AnnouncementStore store;
  late SubscriptionStore subs;
  late EpisodeAlertLog log;
  final now = DateTime(2026, 12, 24, 12);
  final nowMs = now.millisecondsSinceEpoch;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('episode-alerts-121');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    await SubscriptionStore.init();
    store = AnnouncementStore();
    subs = SubscriptionStore();
    log = EpisodeAlertLog(store, clock: FakeClock(now));
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Map<String, String?> datesByBody() =>
      {for (final a in store.all()) a.body: a.date};

  test('at di luar rentang DateTime tidak membatalkan antrean', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"One","episode":1,'
      '"at":99999999999999999},'
      '{"apiName":"A","url":"https://a.test/1","title":"Two","episode":2,'
      '"at":-99999999999999999},'
      '{"apiName":"A","url":"https://a.test/1","title":"Three","episode":3,'
      '"at":1700000000000}]',
      subs,
    );
    final dates = datesByBody();
    expect(dates.length, 3);
    expect(dates['Episode 1 is out'], '2026-12-24');
    expect(dates['Episode 2 is out'], '2026-12-24');
    final valid = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    expect(
      dates['Episode 3 is out'],
      '${valid.year.toString().padLeft(4, '0')}-'
      '${valid.month.toString().padLeft(2, '0')}-'
      '${valid.day.toString().padLeft(2, '0')}',
    );
  });

  test('at nol/negatif/jauh masa depan jatuh ke sekarang', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"One","episode":1,'
      '"at":0},'
      '{"apiName":"A","url":"https://a.test/1","title":"Two","episode":2,'
      '"at":-1700000000000},'
      '{"apiName":"A","url":"https://a.test/1","title":"Three","episode":3,'
      '"at":4102444800000}]',
      subs,
    );
    expect(store.all().map((a) => a.date).toSet(), {'2026-12-24'});
    expect(store.all().length, 3);
  });

  test('at sah lampau dan skew masa depan dekat dipertahankan', () async {
    final nearFuture = nowMs + 3600000;
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"One","episode":1,'
      '"at":$nearFuture},'
      '{"apiName":"A","url":"https://a.test/1","title":"Two","episode":2,'
      '"at":${nowMs - 86400000}}]',
      subs,
    );
    final dates = datesByBody();
    expect(dates['Episode 1 is out'], '2026-12-24');
    expect(dates['Episode 2 is out'], '2026-12-23');
  });

  test('batas toleransi skew tepat satu hari', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"One","episode":1,'
      '"at":${nowMs + 86400000}},'
      '{"apiName":"A","url":"https://a.test/1","title":"Two","episode":2,'
      '"at":${nowMs + 86400001}}]',
      subs,
    );
    final dates = datesByBody();
    expect(dates['Episode 1 is out'], '2026-12-25');
    expect(dates['Episode 2 is out'], '2026-12-24');
  });
}
