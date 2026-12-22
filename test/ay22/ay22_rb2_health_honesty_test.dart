import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_health_dashboard.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AY22 gelombang-22 RB2: dashboard kesehatan jujur soal
/// kesegaran, record junk tidak jadi healthy palsu, outcome
/// empty tercatat apa adanya.
void main() {
  final now = DateTime.fromMillisecondsSinceEpoch(1700000000000);

  SourceHealthRecord rec({
    SourceHealth status = SourceHealth.ok,
    String reason = 'ok',
    required int ageMs,
    int? responseMs = 300,
  }) => SourceHealthRecord(
    status: status,
    reason: reason,
    checkedAtMs: now.millisecondsSinceEpoch - ageMs,
    responseMs: responseMs,
    lastSuccessAtMs: now.millisecondsSinceEpoch - ageMs,
  );

  SourceHealthDashboard build(Map<String, SourceHealthRecord?> records) =>
      buildSourceHealthDashboard(
        sources: [(id: EntityId('a'), name: 'Alpha')],
        recordOf: (id) => records[id],
        trustById: {EntityId('a'): SourceTrustLabel.official},
        activeId: EntityId('other'),
        block: null,
        now: now,
      );

  group('kesegaran dashboard', () {
    test('failed segar tetap failed, basi jadi notChecked retryable', () {
      final fresh = build({
        'a': rec(
          status: SourceHealth.dead,
          reason: 'error',
          ageMs: 5 * 60 * 1000,
        ),
      });
      expect(fresh.entries.single.status, SourceDashboardStatus.failed);

      final stale = build({
        'a': rec(
          status: SourceHealth.dead,
          reason: 'error',
          ageMs: 31 * 60 * 1000,
        ),
      });
      final e = stale.entries.single;
      expect(e.status, SourceDashboardStatus.notChecked);
      expect(e.canSwitch, isFalse);
      expect(e.latencyMs, isNull);
      expect(e.lastCheckedAt, isNotNull);
      expect(e.lastSuccessAt, isNotNull);
    });

    test('timeout/blocked basi jadi notChecked', () {
      for (final reason in ['timeout', 'blocked']) {
        final d = build({
          'a': rec(reason: reason, ageMs: 2 * 3600 * 1000),
        });
        expect(
          d.entries.single.status,
          SourceDashboardStatus.notChecked,
          reason: reason,
        );
      }
    });

    test('healthy segar bisa switch, basi 25 jam tidak', () {
      final fresh = build({'a': rec(ageMs: 3600 * 1000)});
      expect(fresh.entries.single.status, SourceDashboardStatus.healthy);
      expect(fresh.entries.single.canSwitch, isTrue);

      final stale = build({'a': rec(ageMs: 25 * 3600 * 1000)});
      final e = stale.entries.single;
      expect(e.status, SourceDashboardStatus.notChecked);
      expect(e.canSwitch, isFalse);
      expect(e.latencyMs, isNull);
    });

    test('tanpa now perilaku lama persis (record lama tetap failed)', () {
      final d = buildSourceHealthDashboard(
        sources: [(id: EntityId('a'), name: 'Alpha')],
        recordOf: (_) => rec(
          status: SourceHealth.dead,
          reason: 'error',
          ageMs: 365 * 24 * 3600 * 1000,
        ),
        trustById: const {},
        activeId: null,
        block: null,
      );
      expect(d.entries.single.status, SourceDashboardStatus.failed);
    });
  });

  group('record junk fail-closed', () {
    test('status asing bukan healthy palsu', () {
      expect(
        SourceHealthRecord.fromMap({
          'status': 'banana',
          'reason': 'ok',
          'checkedAtMs': 1700000000000,
        }),
        isNull,
      );
    });

    test('checkedAtMs nol/negatif ditolak', () {
      for (final ms in [0, -5]) {
        expect(
          SourceHealthRecord.fromMap({
            'status': 'ok',
            'reason': 'ok',
            'checkedAtMs': ms,
          }),
          isNull,
        );
      }
    });

    test('responseMs/lastSuccess negatif jadi null', () {
      final r = SourceHealthRecord.fromMap({
        'status': 'ok',
        'reason': 'ok',
        'checkedAtMs': 1700000000000,
        'responseMs': -50,
        'lastSuccessAtMs': -1,
      });
      expect(r, isNotNull);
      expect(r!.responseMs, isNull);
      expect(r.lastSuccessAtMs, isNull);
    });
  });

  group('record outcome', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay22_health');
      Hive.init(dir.path);
      await Hive.openBox(SourceHealthStore.boxName);
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('empty tercatat reason empty, hidup, lastSuccess utuh', () async {
      final store = SourceHealthStore(
        clock: FakeClock(DateTime.fromMillisecondsSinceEpoch(1700000000000)),
      );
      await store.record(EntityId('novelbin'), SourceOutcome.empty,
          responseMs: 120);
      final r = store.recordOf(EntityId('novelbin'));
      expect(r?.reason, 'empty');
      expect(r?.status, SourceHealth.ok);
      expect(r?.lastSuccessAtMs, 1700000000000);
      expect(store.isSkippable(EntityId('novelbin')), isFalse);
    });

    test('responseMs negatif tidak disimpan', () async {
      final store = SourceHealthStore(
        clock: FakeClock(DateTime.fromMillisecondsSinceEpoch(1700000000000)),
      );
      await store.record(EntityId('x'), SourceOutcome.ok, responseMs: -9);
      expect(store.recordOf(EntityId('x'))?.responseMs, isNull);
    });
  });
}
