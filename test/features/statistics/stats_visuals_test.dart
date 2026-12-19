import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/stats/stats_aggregate.dart';
import 'package:hutatsu/features/statistics/stats_visuals.dart';

StatsDay day(String date, {int recorded = 0, int estimated = 0}) => StatsDay(
  localDate: date,
  recordedMs: recorded,
  estimatedMs: estimated,
  active: recorded + estimated >= kStatsActiveDayMs,
);

String fmt(int ms) => '${ms ~/ 60000} min';

void main() {
  // 2026-12-16 is a Wednesday; its week starts Monday 2026-12-14.
  const today = '2026-12-16';

  group('statsWeekStart', () {
    test('Monday of the containing week, Sunday belongs to prior', () {
      expect(statsWeekStart('2026-12-14'), '2026-12-14'); // Monday
      expect(statsWeekStart('2026-12-16'), '2026-12-14'); // Wednesday
      expect(statsWeekStart('2026-12-20'), '2026-12-14'); // Sunday
      expect(statsWeekStart('2027-01-01'), '2026-12-28'); // year edge
    });
  });

  group('statsHeatmapWeeks', () {
    test('26 aligned week columns, future null, missing days zero', () {
      final weeks = statsHeatmapWeeks([
        day(today, recorded: 3600000),
        day('2026-12-14', estimated: 600000),
      ], today: today);
      expect(weeks, hasLength(26));
      expect(weeks.every((w) => w.length == 7), isTrue);
      final last = weeks.last;
      expect(last[0]!.localDate, '2026-12-14'); // Monday
      expect(last[0]!.estimatedMs, 600000);
      expect(last[1]!.localDate, '2026-12-15');
      expect(last[1]!.totalMs, 0); // explicit zero, not skipped
      expect(last[2]!.localDate, today);
      expect(last[2]!.recordedMs, 3600000);
      expect(last[3], isNull); // Thursday is still future
      expect(last[6], isNull);
      // First column starts exactly 25 weeks before this Monday.
      expect(weeks.first[0]!.localDate, '2026-06-22');
    });

    test('days before the period window are masked, not zero', () {
      final weeks = statsHeatmapWeeks(
        [day('2026-12-01', recorded: 60000)],
        today: today,
        weeks: 6,
        windowStart: '2026-12-01',
      );
      final cells = weeks.expand((w) => w).toList();
      final dec1 = cells.whereType<StatsDay>().firstWhere(
        (d) => d.localDate == '2026-12-01',
      );
      expect(dec1.recordedMs, 60000);
      // 2026-11-30 is inside the 6-week grid but before the period:
      // masked (null), never an invented empty day.
      final nov30Index = cells.indexWhere(
        (d) => d?.localDate == '2026-11-30',
      );
      expect(nov30Index, -1);
      expect(cells.where((d) => d == null).length, greaterThan(3));
    });

    test('days older than the window do not shift the grid', () {
      final weeks = statsHeatmapWeeks([
        day('2020-01-01', recorded: 999000),
      ], today: today);
      expect(weeks.last[2]!.totalMs, 0);
      expect(
        weeks.expand((w) => w).whereType<StatsDay>().every(
          (d) => d.totalMs == 0,
        ),
        isTrue,
      );
    });
  });

  group('statsIntensityLevel', () {
    test('buckets by fraction of the busiest day', () {
      expect(statsIntensityLevel(0, 100), 0);
      expect(statsIntensityLevel(50, 0), 0);
      expect(statsIntensityLevel(25, 100), 1);
      expect(statsIntensityLevel(26, 100), 2);
      expect(statsIntensityLevel(75, 100), 3);
      expect(statsIntensityLevel(76, 100), 4);
      expect(statsIntensityLevel(100, 100), 4);
    });
  });

  group('statsWeeklyTotals', () {
    test('12 explicit weeks, split buckets, Monday boundary', () {
      final weeks = statsWeeklyTotals([
        day('2026-12-13', recorded: 60000), // Sunday: previous week
        day('2026-12-14', recorded: 120000, estimated: 60000), // Monday
        day(today, estimated: 180000),
        day('2020-01-01', recorded: 999000), // outside: ignored
      ], today: today);
      expect(weeks, hasLength(12));
      expect(weeks.last.weekStart, '2026-12-14');
      expect(weeks.last.recordedMs, 120000);
      expect(weeks.last.estimatedMs, 240000);
      expect(weeks[10].weekStart, '2026-12-07');
      expect(weeks[10].recordedMs, 60000);
      expect(weeks.first.totalMs, 0);
    });
  });

  group('widgets', () {
    testWidgets('heatmap renders with one summary, no titles', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatsHeatmap(
              daily: [
                day(today, recorded: 3600000, estimated: 1800000),
                day('2026-12-15', recorded: 600000),
              ],
              today: today,
              formatMs: fmt,
            ),
          ),
        ),
      );
      expect(find.textContaining('More credited time'), findsOneWidget);
      final semantics = tester.getSemantics(find.byType(StatsHeatmap));
      expect(semantics.label, contains('2 active days'));
      expect(semantics.label, contains('60 min recorded'));
      expect(semantics.label, contains('30 min estimated'));
    });

    testWidgets('weekly bars label the split, never a summed total', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatsWeeklyBars(
              daily: [day(today, recorded: 3600000, estimated: 1800000)],
              today: today,
              formatMs: fmt,
              recordedLabel: 'Recorded time',
              estimatedLabel: 'Estimated time',
            ),
          ),
        ),
      );
      expect(find.text('60 min + 30 min'), findsOneWidget);
      expect(find.textContaining('90 min'), findsNothing);
      expect(
        find.textContaining('Recorded time (solid)'),
        findsOneWidget,
      );
    });

    testWidgets('genre bars cap at five and spell the split', (
      tester,
    ) async {
      final genres = [
        for (var i = 0; i < 7; i++)
          RankedStat(
            key: 'g$i',
            name: 'Genre$i',
            recordedMs: (7 - i) * 600000,
            estimatedMs: 600000,
            completedUnits: i,
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatsGenreBars(genres: genres, formatMs: fmt),
          ),
        ),
      );
      expect(find.textContaining('Genre0 · 70 min recorded'), findsOneWidget);
      expect(find.textContaining('Genre4'), findsOneWidget);
      expect(find.textContaining('Genre5'), findsNothing);
      expect(find.textContaining('Genre6'), findsNothing);
    });

    testWidgets('empty daily renders honest zero summaries', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                StatsHeatmap(daily: const [], today: today, formatMs: fmt),
                StatsWeeklyBars(
                  daily: const [],
                  today: today,
                  formatMs: fmt,
                  recordedLabel: 'Recorded time',
                  estimatedLabel: 'Estimated time',
                ),
              ],
            ),
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(StatsHeatmap)).label,
        contains('no credited time'),
      );
      expect(
        tester.getSemantics(find.byType(StatsWeeklyBars)).label,
        contains('no credited time'),
      );
    });
  });
}
