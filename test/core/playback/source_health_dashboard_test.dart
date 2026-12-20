import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_health_dashboard.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/playback/source_transparency.dart'
    show SourceTransparencyBlock;
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// UX5 dashboard: honest status/latency/last-success from stored
/// records only, and one-tap switching only through every gate.
void main() {
  SourceHealthRecord rec({
    SourceHealth status = SourceHealth.ok,
    int checkedAtMs = 100000,
    int? responseMs = 300,
    int? lastSuccessAtMs = 90000,
  }) => SourceHealthRecord(
    status: status,
    reason: status.name,
    checkedAtMs: checkedAtMs,
    responseMs: responseMs,
    lastSuccessAtMs: lastSuccessAtMs,
  );

  SourceHealthDashboard build({
    Map<String, SourceHealthRecord?> records = const {},
    Map<EntityId, SourceTrustLabel> trust = const {},
    EntityId? activeId,
    SourceTransparencyBlock? block,
  }) => buildSourceHealthDashboard(
    sources: [
      (id: EntityId('a'), name: 'Alpha'),
      (id: EntityId('b'), name: 'Beta'),
      (id: EntityId('c'), name: 'Gamma'),
    ],
    recordOf: (id) => records[id],
    trustById: trust,
    activeId: activeId,
    block: block,
  );

  group('honest status', () {
    test('no record is not checked yet, never healthy', () {
      final d = build();
      expect(d.entries, hasLength(3));
      expect(
        d.entries.every(
          (e) => e.status == SourceDashboardStatus.notChecked,
        ),
        isTrue,
      );
      expect(d.entries.every((e) => e.latencyMs == null), isTrue);
      expect(d.entries.every((e) => !e.canSwitch), isTrue);
    });

    test('healthy, slow and failed sort in that order', () {
      final d = build(
        records: {
          'a': rec(status: SourceHealth.dead, responseMs: 50),
          'b': rec(responseMs: 9000),
          'c': rec(responseMs: 200),
        },
      );
      expect(d.entries.map((e) => e.id), ['c', 'b', 'a']);
      expect(d.entries[0].status, SourceDashboardStatus.healthy);
      expect(d.entries[0].latencyMs, 200);
      expect(d.entries[1].status, SourceDashboardStatus.slow);
      expect(d.entries[2].status, SourceDashboardStatus.failed);
      // A failure's elapsed time is not latency.
      expect(d.entries[2].latencyMs, isNull);
      // Last success survives the failure.
      expect(
        d.entries[2].lastSuccessAt,
        DateTime.fromMillisecondsSinceEpoch(90000),
      );
    });
  });

  group('switch gates', () {
    test('healthy official non-active source can switch', () {
      final d = build(
        records: {'a': rec()},
        trust: {EntityId('a'): SourceTrustLabel.official},
        activeId: EntityId('b'),
      );
      expect(d.entries.firstWhere((e) => e.id == 'a').canSwitch, isTrue);
    });

    test('unverified provenance is visible but not switchable', () {
      final d = build(records: {'a': rec()});
      final a = d.entries.firstWhere((e) => e.id == 'a');
      expect(a.trust, SourceTrustLabel.unverified);
      expect(a.canSwitch, isFalse);
    });

    test('community installed source keeps its label and can switch', () {
      final d = build(
        records: {'a': rec()},
        trust: {EntityId('a'): SourceTrustLabel.community},
      );
      final a = d.entries.firstWhere((e) => e.id == 'a');
      expect(a.trust, SourceTrustLabel.community);
      expect(a.canSwitch, isTrue);
    });

    test('failed or active source cannot switch', () {
      final d = build(
        records: {
          'a': rec(status: SourceHealth.dead),
          'b': rec(),
        },
        trust: {
          EntityId('a'): SourceTrustLabel.official,
          EntityId('b'): SourceTrustLabel.official,
        },
        activeId: EntityId('b'),
      );
      expect(d.entries.every((e) => !e.canSwitch), isTrue);
      expect(d.entries.firstWhere((e) => e.id == 'b').isActive, isTrue);
    });

    test('blocked privacy gate names no sources at all', () {
      for (final block in SourceTransparencyBlock.values) {
        final d = build(records: {'a': rec()}, block: block);
        expect(d.entries, isEmpty, reason: '$block');
        expect(d.block, block);
      }
    });
  });

  group('store last success', () {
    late Directory tmp;
    late FakeClock clock;
    late SourceHealthStore store;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('health_dashboard');
      Hive.init(tmp.path);
      await SourceHealthStore.init();
      clock = FakeClock(DateTime.fromMillisecondsSinceEpoch(1000000));
      store = SourceHealthStore(clock: clock);
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('success stamps last success, failure preserves it', () async {
      await store.record(EntityId('a'), SourceOutcome.ok, responseMs: 120);
      expect(store.recordOf(EntityId('a'))?.lastSuccessAtMs, 1000000);
      clock.advance(const Duration(hours: 2));
      await store.record(EntityId('a'), SourceOutcome.error, responseMs: 30);
      final r = store.recordOf(EntityId('a'));
      expect(r?.status, SourceHealth.dead);
      expect(r?.lastSuccessAtMs, 1000000);
      expect(r?.checkedAtMs, 1000000 + 2 * 3600 * 1000);
    });

    test('timeout and blocked do not stamp success', () async {
      await store.record(EntityId('a'), SourceOutcome.timeout);
      expect(store.recordOf(EntityId('a'))?.lastSuccessAtMs, isNull);
      await store.record(EntityId('a'), SourceOutcome.blocked);
      expect(store.recordOf(EntityId('a'))?.lastSuccessAtMs, isNull);
      await store.record(EntityId('a'), SourceOutcome.empty);
      expect(store.recordOf(EntityId('a'))?.lastSuccessAtMs, isNotNull);
    });

    test('old records without the field read as unknown', () {
      final r = SourceHealthRecord.fromMap({
        'status': 'ok',
        'reason': 'ok',
        'checkedAtMs': 42,
        'responseMs': 10,
      });
      expect(r?.lastSuccessAtMs, isNull);
      expect(r?.lastSuccessAt, isNull);
    });
  });
}
