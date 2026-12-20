import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/stats/stats_aggregate.dart';

LedgerEntry e({
  String profileId = 'p1',
  String showId = 'show1',
  String? unit = 'ep1',
  required String localDate,
  int recordedMs = 0,
  int estimatedMs = 0,
  bool completed = false,
}) => LedgerEntry(
  profileId: profileId,
  localDate: localDate,
  kind: StatsKind.watch,
  sourceId: 'src',
  showId: showId,
  identityKey: statsIdentityKey(sourceId: 'src', showId: showId),
  unitKey: unit,
  title: 'Judul',
  recordedMs: recordedMs,
  estimatedMs: estimatedMs,
  completed: completed,
);

StatsResult agg(
  List<LedgerEntry> xs, {
  StatsPeriod period = StatsPeriod.all,
  DateTime? now,
}) => aggregateStats(
  xs,
  profileId: 'p1',
  period: period,
  nowLocal: now ?? DateTime(2026, 12, 16, 12),
);

void main() {
  group('StatsResult.daily (UX17)', () {
    test('empty ledger has an empty daily series', () {
      expect(agg([]).daily, isEmpty);
    });

    test('per-day split stays recorded vs estimated, ascending', () {
      final r = agg([
        e(localDate: '2026-12-16', recordedMs: 3600000, estimatedMs: 600000),
        e(
          localDate: '2026-12-14',
          showId: 'show2',
          recordedMs: 120000,
          completed: true,
        ),
        e(
          localDate: '2026-12-16',
          showId: 'show3',
          unit: 'ep2',
          estimatedMs: 300000,
        ),
      ]);
      expect(r.daily.map((d) => d.localDate), ['2026-12-14', '2026-12-16']);
      expect(r.daily[0].recordedMs, 120000);
      expect(r.daily[0].estimatedMs, 0);
      expect(r.daily[0].active, isTrue);
      expect(r.daily[1].recordedMs, 3600000);
      expect(r.daily[1].estimatedMs, 900000);
      // The daily series reconciles with the headline buckets.
      expect(
        r.daily.fold<int>(0, (a, d) => a + d.recordedMs),
        r.recordedMs,
      );
      expect(
        r.daily.fold<int>(0, (a, d) => a + d.estimatedMs),
        r.estimatedMs,
      );
    });

    test('duplicate daily row is merged once, never double-counted', () {
      final r = agg([
        e(localDate: '2026-12-16', recordedMs: 3600000),
        e(localDate: '2026-12-16', recordedMs: 3600000),
        e(localDate: '2026-12-16', recordedMs: 1800000),
      ]);
      expect(r.daily, hasLength(1));
      expect(r.daily.single.recordedMs, 3600000);
    });

    test('other profile and future days never enter the series', () {
      final r = agg([
        e(localDate: '2026-12-16', recordedMs: 60000),
        e(profileId: 'p2', localDate: '2026-12-15', recordedMs: 999000),
        e(localDate: '2026-12-17', showId: 'show9', recordedMs: 999000),
      ]);
      expect(r.daily.map((d) => d.localDate), ['2026-12-16']);
    });

    test('period scopes the series like every other number', () {
      final r = agg(
        [
          e(localDate: '2026-11-30', recordedMs: 60000),
          e(localDate: '2026-12-01', showId: 'show2', recordedMs: 120000),
        ],
        period: StatsPeriod.month,
      );
      expect(r.daily.map((d) => d.localDate), ['2026-12-01']);
      expect(r.daily.single.recordedMs, r.recordedMs);
    });

    test('active rule: threshold or a completion, not mere presence', () {
      final r = agg([
        // 30s credited, no completion: present but not active.
        e(localDate: '2026-12-14', recordedMs: 30000),
        // Zero credited time but a completed unit: active.
        e(localDate: '2026-12-15', showId: 'show2', completed: true),
        // Exactly the threshold: active.
        e(localDate: '2026-12-16', showId: 'show3', recordedMs: 60000),
      ]);
      expect(r.daily.map((d) => d.active), [false, true, true]);
      expect(r.activeDays, 2);
    });
  });
}
