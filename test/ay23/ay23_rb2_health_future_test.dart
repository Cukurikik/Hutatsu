import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_health_dashboard.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AY23 gelombang-23 RB2: timestamp masa depan (jam mundur /
/// record junk) tidak boleh membuat kesehatan segar selamanya.
/// Dead masa depan tidak di-skip bertahun-tahun, dashboard
/// tidak healthy/failed abadi, strike playback masa depan
/// tidak mengalahkan jendela 14 hari, lastSuccess sesudah
/// checkedAt mustahil dibaca null.
void main() {
  const nowMs = 1700000000000;
  final now = DateTime.fromMillisecondsSinceEpoch(nowMs);
  const yearMs = 365 * 24 * 3600 * 1000;

  SourceHealthDashboard build(SourceHealthRecord r) =>
      buildSourceHealthDashboard(
        sources: [(id: EntityId('a'), name: 'Alpha')],
        recordOf: (_) => r,
        trustById: {EntityId('a'): SourceTrustLabel.official},
        activeId: EntityId('other'),
        block: null,
        now: now,
      );

  group('dashboard masa depan', () {
    test('healthy masa depan jadi notChecked, switch dicabut', () {
      final d = build(
        const SourceHealthRecord(
          status: SourceHealth.ok,
          reason: 'ok',
          checkedAtMs: nowMs + yearMs,
          responseMs: 100,
          lastSuccessAtMs: nowMs + yearMs,
        ),
      );
      final e = d.entries.single;
      expect(e.status, SourceDashboardStatus.notChecked);
      expect(e.canSwitch, isFalse);
      expect(e.latencyMs, isNull);
      expect(e.lastCheckedAt, isNotNull);
    });

    test('failed masa depan jadi notChecked retryable', () {
      final d = build(
        const SourceHealthRecord(
          status: SourceHealth.dead,
          reason: 'error',
          checkedAtMs: nowMs + yearMs,
        ),
      );
      expect(d.entries.single.status, SourceDashboardStatus.notChecked);
    });
  });

  test('fromMap lastSuccess sesudah checkedAt jadi null', () {
    final r = SourceHealthRecord.fromMap({
      'status': 'ok',
      'reason': 'ok',
      'checkedAtMs': nowMs,
      'lastSuccessAtMs': nowMs + yearMs,
    });
    expect(r, isNotNull);
    expect(r!.lastSuccessAtMs, isNull);
    final sane = SourceHealthRecord.fromMap({
      'status': 'ok',
      'reason': 'ok',
      'checkedAtMs': nowMs,
      'lastSuccessAtMs': nowMs - 1000,
    });
    expect(sane!.lastSuccessAtMs, nowMs - 1000);
  });

  group('store masa depan', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay23_health');
      Hive.init(dir.path);
      await Hive.openBox(SourceHealthStore.boxName);
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('dead masa depan tidak skippable, status retryable', () async {
      await Hive.box(SourceHealthStore.boxName).put('a', {
        'status': 'dead',
        'reason': 'error',
        'checkedAtMs': nowMs + yearMs,
      });
      final store = SourceHealthStore(clock: FakeClock(now));
      expect(store.isSkippable(EntityId('a')), isFalse);
      expect(store.statusOf(EntityId('a')), SourceHealth.ok);
    });

    test('dead segar sungguhan tetap skippable (pin)', () async {
      await Hive.box(SourceHealthStore.boxName).put('a', {
        'status': 'dead',
        'reason': 'error',
        'checkedAtMs': nowMs - 5 * 60 * 1000,
      });
      final store = SourceHealthStore(clock: FakeClock(now));
      expect(store.isSkippable(EntityId('a')), isTrue);
      expect(store.statusOf(EntityId('a')), SourceHealth.dead);
    });

    test('strike playback masa depan tidak dihitung', () async {
      await Hive.box(SourceHealthStore.boxName).put('play::a', {
        for (var i = 0; i < 6; i++) 't$i': nowMs + yearMs,
        'recent': nowMs - 1000,
      });
      final store = SourceHealthStore(clock: FakeClock(now));
      expect(store.playbackFailures(EntityId('a')), 1);
      expect(store.playbackLooksDead(EntityId('a')), isFalse);
    });

    test('recordPlayback memangkas strike masa depan', () async {
      await Hive.box(SourceHealthStore.boxName).put('play::a', {
        for (var i = 0; i < 6; i++) 't$i': nowMs + yearMs,
      });
      final store = SourceHealthStore(clock: FakeClock(now));
      await store.recordPlayback(EntityId('a'), 'baru', ok: false);
      expect(store.playbackFailures(EntityId('a')), 1);
      final raw = Hive.box(SourceHealthStore.boxName).get('play::a') as Map;
      expect(raw.length, 1);
    });
  });
}
