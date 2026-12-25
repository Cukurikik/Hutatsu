import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/time/clock.dart';

/// Siklus123 durian: antrean alert native yang at-nya jauh di
/// masa lalu (epoch detik terbaca sebagai milidetik, at=1,
/// tahun 2000) tidak boleh tercatat dengan tanggal absurd yang
/// memin alert di dasar urutan inbox; semuanya jatuh ke waktu
/// sekarang per item, at sah dipertahankan persis.
void main() {
  late Directory dir;
  late AnnouncementStore store;
  late SubscriptionStore subs;
  late EpisodeAlertLog log;
  final now = DateTime(2026, 12, 24, 12);
  final nowMs = now.millisecondsSinceEpoch;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('episode-alerts-123');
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

  test('at jauh masa lalu jatuh ke sekarang per item', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"One","episode":1,'
      '"at":1},'
      '{"apiName":"A","url":"https://a.test/1","title":"Two","episode":2,'
      '"at":1766534400},'
      '{"apiName":"A","url":"https://a.test/1","title":"Three","episode":3,'
      '"at":946684800000}]',
      subs,
    );
    expect(store.all().length, 3);
    expect(store.all().map((a) => a.date).toSet(), {'2026-12-24'});
  });

  test('at sah lama dipertahankan persis', () async {
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"One","episode":1,'
      '"at":1700000000000},'
      '{"apiName":"A","url":"https://a.test/1","title":"Two","episode":2,'
      '"at":${nowMs - 30 * 86400000}}]',
      subs,
    );
    final dates = datesByBody();
    final valid = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    expect(
      dates['Episode 1 is out'],
      '${valid.year.toString().padLeft(4, '0')}-'
      '${valid.month.toString().padLeft(2, '0')}-'
      '${valid.day.toString().padLeft(2, '0')}',
    );
    expect(dates['Episode 2 is out'], '2026-11-24');
  });

  test('batas masa lalu tepat 1826 hari', () async {
    final floor = nowMs - 1826 * 86400000;
    await log.recordFromJson(
      '[{"apiName":"A","url":"https://a.test/1","title":"One","episode":1,'
      '"at":$floor},'
      '{"apiName":"A","url":"https://a.test/1","title":"Two","episode":2,'
      '"at":${floor - 1}}]',
      subs,
    );
    final dates = datesByBody();
    final valid = DateTime.fromMillisecondsSinceEpoch(floor);
    expect(
      dates['Episode 1 is out'],
      '${valid.year.toString().padLeft(4, '0')}-'
      '${valid.month.toString().padLeft(2, '0')}-'
      '${valid.day.toString().padLeft(2, '0')}',
    );
    expect(dates['Episode 2 is out'], '2026-12-24');
  });
}
