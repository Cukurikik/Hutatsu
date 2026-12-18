import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/stats/stats_aggregate.dart';

LedgerEntry e({
  String profileId = 'p1',
  StatsKind kind = StatsKind.watch,
  String sourceId = 'src',
  String showId = 'show1',
  String? url,
  String? unit = 'ep1',
  String title = 'Judul',
  List<String> genres = const [],
  String format = 'anime',
  required String localDate,
  int recordedMs = 0,
  int estimatedMs = 0,
  int unknownUnits = 0,
  bool completed = false,
  int schemaVersion = 1,
  bool? isAdult,
  List<String> externalKeys = const [],
}) => LedgerEntry(
  profileId: profileId,
  localDate: localDate,
  kind: kind,
  sourceId: sourceId,
  showId: showId,
  identityKey: statsIdentityKey(
    sourceId: sourceId,
    showId: showId,
    showUrl: url,
  ),
  unitKey: unit,
  title: title,
  genres: genres,
  format: format,
  recordedMs: recordedMs,
  estimatedMs: estimatedMs,
  unknownUnits: unknownUnits,
  completed: completed,
  schemaVersion: schemaVersion,
  isAdult: isAdult,
  externalKeys: externalKeys,
);

StatsResult agg(
  List<LedgerEntry> xs, {
  String profileId = 'p1',
  StatsPeriod period = StatsPeriod.all,
  DateTime? now,
  bool kidsSafeOnly = false,
}) => aggregateStats(
  xs,
  profileId: profileId,
  period: period,
  nowLocal: now ?? DateTime(2026, 12, 16, 12),
  kidsSafeOnly: kidsSafeOnly,
);

void main() {
  group('aggregateStats', () {
    test('empty is an honest empty state', () {
      final r = agg([]);
      expect(r.isEmpty, isTrue);
      expect(r.recordedMs, 0);
      expect(r.topGenres, isEmpty);
      expect(r.currentStreak, 0);
      expect(r.invalidEntries, 0);
    });

    test('only the requested profile is counted; empty profile throws', () {
      final r = agg([
        e(localDate: '2026-12-16', recordedMs: 60000),
        e(
          profileId: 'p2',
          localDate: '2026-12-16',
          recordedMs: 999000,
          completed: true,
        ),
      ]);
      expect(r.recordedMs, 60000);
      expect(r.episodesFinished, 0);
      expect(() => agg([], profileId: ''), throwsArgumentError);
    });

    test('recorded, estimated and unknown stay in separate buckets', () {
      final r = agg([
        e(localDate: '2026-12-16', recordedMs: 3600000),
        e(
          kind: StatsKind.read,
          format: 'manga',
          localDate: '2026-12-16',
          estimatedMs: 1800000,
          unit: 'ch1',
          completed: true,
        ),
        e(
          localDate: '2026-12-16',
          unit: 'ep2',
          unknownUnits: 1,
          completed: true,
        ),
      ]);
      expect(r.recordedMs, 3600000);
      expect(r.estimatedMs, 1800000);
      expect(r.unknownUnits, 1);
      expect(r.episodesFinished, 1);
      expect(r.chaptersFinished, 1);
    });

    test('completed units are unique and sticky across rewatches', () {
      final r = agg([
        e(localDate: '2026-12-14', recordedMs: 1000, completed: true),
        e(localDate: '2026-12-15', recordedMs: 2000, completed: true),
        e(localDate: '2026-12-16', recordedMs: 3000),
        e(localDate: '2026-12-16', unit: 'ep2', completed: true),
      ]);
      expect(r.episodesFinished, 2);
      expect(r.recordedMs, 6000);
    });

    test('identity-less rows count time but never units or top titles', () {
      final r = agg([
        e(
          showId: '',
          localDate: '2026-12-16',
          recordedMs: 120000,
          genres: const ['Action'],
          completed: true,
        ),
        e(
          showId: '',
          localDate: '2026-12-16',
          recordedMs: 120000,
          genres: const ['Action'],
          completed: true,
        ),
      ]);
      expect(r.recordedMs, 240000);
      expect(r.episodesFinished, 0);
      expect(r.topTitles, isEmpty);
      expect(r.topGenres.single.name, 'Action');
    });

    test('canonical identity: url change same, source change different', () {
      final r = agg([
        e(localDate: '2026-12-16', url: 'https://a', recordedMs: 1000),
        e(localDate: '2026-12-16', url: 'https://b', unit: 'ep2', recordedMs: 2000),
        e(
          sourceId: 'other',
          localDate: '2026-12-16',
          recordedMs: 4000,
          title: 'Lain',
        ),
      ]);
      expect(r.topTitles, hasLength(2));
      expect(r.recordedMs, 7000);
    });

    test('duplicate daily rows merge by max credit, never by sum', () {
      final r = agg([
        e(localDate: '2026-12-16', recordedMs: 300000),
        e(localDate: '2026-12-16', recordedMs: 420000),
        e(localDate: '2026-12-16', recordedMs: 420000),
      ]);
      expect(r.recordedMs, 420000);
    });

    test('genre full attribution, dedupe within entry, coverage honest', () {
      final r = agg([
        e(
          localDate: '2026-12-16',
          recordedMs: 600000,
          genres: const ['Action', ' action ', 'Drama'],
        ),
        e(
          showId: 'show2',
          localDate: '2026-12-16',
          recordedMs: 600000,
        ),
      ]);
      final byName = {for (final g in r.topGenres) g.name: g};
      expect(byName['Action']!.recordedMs, 600000);
      expect(byName['Drama']!.recordedMs, 600000);
      expect(r.genreKnownMs, 600000);
      expect(r.genreUnknownMs, 600000);
      expect(r.genreCoverage, 0.5);
    });

    test('unknown genre/format never crowned; synonyms stay separate', () {
      final r = agg([
        e(localDate: '2026-12-16', recordedMs: 900000, format: 'unknown'),
        e(
          showId: 's2',
          localDate: '2026-12-16',
          recordedMs: 1000,
          genres: const ['Sci-Fi'],
        ),
        e(
          showId: 's3',
          localDate: '2026-12-16',
          recordedMs: 1000,
          genres: const ['Science Fiction'],
        ),
      ]);
      expect(r.topGenres.map((g) => g.name), ['Sci-Fi', 'Science Fiction']);
      expect(r.topFormats, hasLength(1));
      expect(r.formatUnknownMs, 900000);
    });

    test('total-order tie-break is permutation invariant', () {
      final rows = [
        e(
          showId: 's1',
          title: 'Beta',
          localDate: '2026-12-16',
          recordedMs: 600000,
          genres: const ['Drama'],
        ),
        e(
          showId: 's2',
          title: 'Alpha',
          localDate: '2026-12-16',
          recordedMs: 600000,
          genres: const ['Action'],
        ),
        e(
          showId: 's3',
          title: 'Gamma',
          localDate: '2026-12-16',
          recordedMs: 600000,
          genres: const ['Comedy'],
          completed: true,
        ),
      ];
      final expected = agg(rows).topGenres.map((g) => g.name).toList();
      expect(expected, ['Comedy', 'Action', 'Drama']);
      final shuffled = [...rows]..shuffle(Random(42));
      expect(agg(shuffled).topGenres.map((g) => g.name), expected);
      expect(
        agg(rows.reversed.toList()).topTitles.map((t) => t.name),
        agg(rows).topTitles.map((t) => t.name),
      );
    });

    test('estimated only breaks recorded ties, never beats recorded', () {
      final r = agg([
        e(
          showId: 's1',
          title: 'A',
          localDate: '2026-12-16',
          recordedMs: 601000,
          genres: const ['Action'],
        ),
        e(
          showId: 's2',
          title: 'B',
          localDate: '2026-12-16',
          recordedMs: 600000,
          estimatedMs: 9999000,
          genres: const ['Drama'],
        ),
      ]);
      expect(r.topGenres.first.name, 'Action');
    });

    test('period ranges are half-open calendar ranges', () {
      final rows = [
        e(localDate: '2026-11-30', recordedMs: 1000),
        e(localDate: '2026-12-01', recordedMs: 2000),
        e(localDate: '2026-12-31', recordedMs: 4000),
        e(localDate: '2027-01-01', recordedMs: 8000),
      ];
      final now = DateTime(2027, 1, 15);
      // Month period is relative to now: use a December "now" for month.
      expect(
        agg(rows, period: StatsPeriod.month, now: DateTime(2026, 12, 31))
            .recordedMs,
        6000,
      );
      expect(
        agg(rows, period: StatsPeriod.year, now: DateTime(2026, 12, 31))
            .recordedMs,
        7000,
      );
      expect(agg(rows, now: now).recordedMs, 15000);
      expect(
        agg(rows, period: StatsPeriod.month, now: DateTime(2026, 2, 10))
            .isEmpty,
        isTrue,
      );
    });

    test('future entries and invalid entries are excluded and counted', () {
      final r = agg([
        e(localDate: '2026-12-17', recordedMs: 999000),
        e(localDate: '2026-12-16', recordedMs: -5),
        e(localDate: 'bukan-tanggal', recordedMs: 1000),
        e(localDate: '2026-12-16', recordedMs: 1000, schemaVersion: 99),
        e(localDate: '2026-12-16', recordedMs: 60000),
      ]);
      expect(r.recordedMs, 60000);
      expect(r.invalidEntries, 3);
      expect(r.currentStreak, 1);
    });

    test('input list is not mutated', () {
      final rows = [
        e(localDate: '2026-12-15', recordedMs: 1000),
        e(localDate: '2026-12-16', recordedMs: 1000),
      ];
      final copy = [...rows];
      agg(rows);
      expect(rows, copy);
    });
  });


    test('streak dedupes duplicate daily rows before the threshold', () {
      final r = agg([
        e(localDate: '2026-12-15', recordedMs: 60000),
        e(localDate: '2026-12-16', recordedMs: 30000),
        e(localDate: '2026-12-16', recordedMs: 30000), // duplicate row
      ]);
      // Today has 30s once, not 60s twice: yesterday keeps the streak.
      expect(r.currentStreak, 1);
      expect(r.longestStreak, 1);
      expect(r.activeDays, 1);
    });

    test('unknown units are unique per unit, not per row', () {
      final r = agg([
        e(localDate: '2026-12-14', unknownUnits: 1, completed: true),
        e(localDate: '2026-12-15', unknownUnits: 1, completed: true),
        e(localDate: '2026-12-15', unknownUnits: 1, completed: true),
        e(localDate: '2026-12-15', unit: 'ep2', unknownUnits: 1,
            completed: true),
      ]);
      expect(r.unknownUnits, 2);
      expect(r.episodesFinished, 2);
    });

    test('zero-ms entries are never crowned top genre/format/title', () {
      final r = agg([
        e(localDate: '2026-12-16', genres: const ['Action'],
            unknownUnits: 1, completed: true),
        e(showId: 's2', title: 'Drama Show', localDate: '2026-12-16',
            recordedMs: 1000, genres: const ['Drama'], format: 'movie'),
      ]);
      expect(r.topGenres.map((g) => g.name), ['Drama']);
      expect(r.topFormats.map((f) => f.name), ['movie']);
      expect(r.topTitles.map((t) => t.name), ['Drama Show']);
    });

  group('streak', () {
    StatsResult streak(List<LedgerEntry> rows, DateTime now) =>
        agg(rows, now: now);

    test('active-day threshold: 59s no, 60s yes, completed yes, sum yes', () {
      expect(
        streak([e(localDate: '2026-12-16', recordedMs: 59000)],
                DateTime(2026, 12, 16))
            .currentStreak,
        0,
      );
      expect(
        streak([e(localDate: '2026-12-16', recordedMs: 60000)],
                DateTime(2026, 12, 16))
            .currentStreak,
        1,
      );
      expect(
        streak([e(localDate: '2026-12-16', completed: true)],
                DateTime(2026, 12, 16))
            .currentStreak,
        1,
      );
      expect(
        streak([
          e(localDate: '2026-12-16', recordedMs: 30000),
          e(showId: 's2', localDate: '2026-12-16', recordedMs: 30000),
        ], DateTime(2026, 12, 16))
            .currentStreak,
        1,
      );
    });

    test('today empty keeps yesterday streak alive for one day', () {
      final rows = [
        e(localDate: '2026-12-14', recordedMs: 60000),
        e(localDate: '2026-12-15', recordedMs: 60000),
      ];
      expect(streak(rows, DateTime(2026, 12, 16, 12)).currentStreak, 2);
      final later = streak(rows, DateTime(2026, 12, 17, 12));
      expect(later.currentStreak, 0);
      expect(later.longestStreak, 2);
    });

    test('a gap breaks the run; longest is separate', () {
      final rows = [
        for (final d in ['2026-12-11', '2026-12-12', '2026-12-14', '2026-12-15', '2026-12-16'])
          e(localDate: d, recordedMs: 60000),
      ];
      final r = streak(rows, DateTime(2026, 12, 16));
      expect(r.currentStreak, 3);
      expect(r.longestStreak, 3);
    });

    test('month, year and leap boundaries are calendar-consecutive', () {
      for (final (a, b, now) in [
        ('2026-01-31', '2026-02-01', DateTime(2026, 2, 1)),
        ('2026-12-31', '2027-01-01', DateTime(2027, 1, 1)),
        ('2028-02-28', '2028-02-29', DateTime(2028, 2, 29)),
        ('2027-02-28', '2027-03-01', DateTime(2027, 3, 1)),
      ]) {
        final r = streak([
          e(localDate: a, recordedMs: 60000),
          e(localDate: b, recordedMs: 60000),
        ], now);
        expect(r.currentStreak, 2, reason: '$a -> $b');
      }
    });

    test('future entry neither extends nor breaks the streak', () {
      final r = streak([
        e(localDate: '2026-12-15', recordedMs: 60000),
        e(localDate: '2026-12-16', recordedMs: 60000),
        e(localDate: '2026-12-17', recordedMs: 60000),
      ], DateTime(2026, 12, 16));
      expect(r.currentStreak, 2);
    });
  });

  test('legacy summary carries counts only, never minutes', () {
    const legacy = LegacySummary(watchTitles: 5, mangaTitles: 2, novelTitles: 1);
    expect(legacy.readTitles, 3);
    expect(legacy.isEmpty, isFalse);
    expect(const LegacySummary().isEmpty, isTrue);
  });

  group('ledger adult proof + external keys (R71 fix)', () {
    test('round-trips explicit adult flag and external keys', () {
      final entry = LedgerEntry(
        profileId: 'p1',
        localDate: '2026-12-16',
        kind: StatsKind.watch,
        sourceId: 'src',
        showId: 'show1',
        title: 'Judul',
        genres: const ['Action'],
        format: 'anime',
        completed: true,
        isAdult: false,
        externalKeys: const ['mal:42'],
      );
      final back = LedgerEntry.fromMap(entry.toMap());
      expect(back?.isAdult, isFalse);
      expect(back?.externalKeys, ['mal:42']);
    });

    test('legacy or wrong-typed adult flag reads unknown, never safe', () {
      final legacy = e(localDate: '2026-12-16').toMap()
        ..remove('isAdult')
        ..remove('externalKeys');
      expect(LedgerEntry.fromMap(legacy)?.isAdult, isNull);
      expect(LedgerEntry.fromMap(legacy)?.externalKeys, isEmpty);
      final wrong = e(localDate: '2026-12-16').toMap()
        ..['isAdult'] = 'no'
        ..['externalKeys'] = [42, 'mal:7', ''];
      expect(LedgerEntry.fromMap(wrong)?.isAdult, isNull);
      expect(LedgerEntry.fromMap(wrong)?.externalKeys, ['mal:7']);
    });


    test('wrong-typed string true is adult evidence, never unknown-safe',
        () {
      for (final spelling in ['true', 'True', ' TRUE ']) {
        final row = e(localDate: '2026-12-16').toMap()
          ..['isAdult'] = spelling;
        expect(LedgerEntry.fromMap(row)?.isAdult, isTrue, reason: spelling);
      }
      // A wrong-typed false is not proof of safety: unknown, not false.
      final row = e(localDate: '2026-12-16').toMap()..['isAdult'] = 'false';
      expect(LedgerEntry.fromMap(row)?.isAdult, isNull);
    });

    test('wrong-typed truthy adult flag is adult evidence (fail-closed)',
        () {
      for (final raw in [1, 1.0, 'yes', 'YES', 'adult', '1', 'on']) {
        final row = e(localDate: '2026-12-16').toMap()..['isAdult'] = raw;
        expect(LedgerEntry.fromMap(row)?.isAdult, isTrue, reason: '$raw');
      }
      for (final raw in [0, '0', 'no', 'off']) {
        final row = e(localDate: '2026-12-16').toMap()..['isAdult'] = raw;
        expect(LedgerEntry.fromMap(row)?.isAdult, isNull, reason: '$raw');
      }
    });

    test('adult merge: true wins, false is proof, unknown stays', () {
      expect(mergeLedgerAdult(true, false), isTrue);
      expect(mergeLedgerAdult(false, true), isTrue);
      expect(mergeLedgerAdult(false, null), isFalse);
      expect(mergeLedgerAdult(null, false), isFalse);
      expect(mergeLedgerAdult(null, null), isNull);
    });
  });

  group('v2 busiest / weekday / average', () {
    test('busiest day: highest total, earliest date wins a tie', () {
      final r = agg([
        e(localDate: '2026-12-15', showId: 's2', recordedMs: 300000,
            estimatedMs: 300000),
        e(localDate: '2026-12-14', recordedMs: 600000),
        e(localDate: '2026-12-16', showId: 's3', recordedMs: 100000),
        // Bigger, but outside the month period below.
        e(localDate: '2026-11-20', showId: 's4', recordedMs: 9000000),
      ], period: StatsPeriod.month);
      expect(r.busiestDay, '2026-12-14');
      expect(r.busiestDayMs, 600000);
      expect(r.busiestDayRecordedMs, 600000);
      expect(r.busiestDayEstimatedMs, 0);
    });

    test('busiest and favorite are null when nothing is credited', () {
      final empty = agg([]);
      expect(empty.busiestDay, isNull);
      expect(empty.favoriteWeekday, isNull);
      expect(empty.weekdayMs, [0, 0, 0, 0, 0, 0, 0]);
      expect(empty.averageMsPerActiveDay, 0);
      final zero = agg([
        e(localDate: '2026-12-16', completed: true, unknownUnits: 1),
      ]);
      expect(zero.busiestDay, isNull);
      expect(zero.favoriteWeekday, isNull);
    });

    test('favorite weekday: Monday-first totals, smallest wins a tie', () {
      // 2026-12-14 Mon, 15 Tue, 16 Wed.
      final tie = agg([
        e(localDate: '2026-12-15', showId: 's2', recordedMs: 600000),
        e(localDate: '2026-12-14', recordedMs: 600000),
      ]);
      expect(tie.favoriteWeekday, 1);
      expect(tie.weekdayMs, [600000, 600000, 0, 0, 0, 0, 0]);
      final wed = agg([
        e(localDate: '2026-12-14', recordedMs: 600000),
        e(localDate: '2026-12-16', showId: 's3', recordedMs: 500000,
            estimatedMs: 400000),
      ]);
      expect(wed.favoriteWeekday, 3);
      expect(wed.favoriteWeekdayRecordedMs, 500000);
      expect(wed.favoriteWeekdayEstimatedMs, 400000);
      expect(wed.weekdayMs[2], 900000);
      expect(() => wed.weekdayMs[0] = 1, throwsUnsupportedError);
    });

    test('average per active day; zero active days means zero average', () {
      final r = agg([
        e(localDate: '2026-12-14', recordedMs: 600000),
        e(localDate: '2026-12-15', showId: 's2', recordedMs: 240000,
            estimatedMs: 60000),
        // 30s, not completed: credited time, but not an active day.
        e(localDate: '2026-12-16', showId: 's3', recordedMs: 30000),
      ]);
      expect(r.activeDays, 2);
      // Numerator is active days only: (600000 + 300000) / 2. The
      // inactive 30s day must not raise the average (old definition
      // counted it: 465000 / 435000).
      expect(r.averageMsPerActiveDay, 450000);
      expect(r.averageRecordedMsPerActiveDay, 420000);
      expect(r.averageEstimatedMsPerActiveDay, 30000);
      final inactive = agg([
        e(localDate: '2026-12-16', recordedMs: 30000),
      ]);
      expect(inactive.activeDays, 0);
      expect(inactive.averageMsPerActiveDay, 0);
      expect(inactive.busiestDay, '2026-12-16');
    });
  });

  group('v2 previous period + trend', () {
    test('previous month: exact range, dedupe, delta percent', () {
      final r = agg([
        e(localDate: '2026-10-31', showId: 'old', recordedMs: 9000000),
        e(localDate: '2026-11-10', recordedMs: 600000, completed: true),
        // Duplicate daily row: max credit, never a second helping.
        e(localDate: '2026-11-10', recordedMs: 600000, completed: true),
        e(localDate: '2026-11-11', kind: StatsKind.read, format: 'manga',
            showId: 'm1', unit: 'ch1', estimatedMs: 300000,
            completed: true),
        e(localDate: '2026-12-01', showId: 's2', recordedMs: 900000,
            estimatedMs: 300000, completed: true),
      ], period: StatsPeriod.month);
      expect(r.prevRecordedMs, 600000);
      expect(r.prevEstimatedMs, 300000);
      expect(r.prevEpisodes, 1);
      expect(r.prevChapters, 1);
      expect(r.prevDeltaPercent, closeTo(33.333, 0.001));
    });

    test('previous year for the year period', () {
      final r = agg([
        e(localDate: '2025-06-01', recordedMs: 1000000, completed: true),
        e(localDate: '2026-06-01', showId: 's2', recordedMs: 500000),
      ], period: StatsPeriod.year, now: DateTime(2026, 6, 15));
      expect(r.prevRecordedMs, 1000000);
      expect(r.prevEpisodes, 1);
      expect(r.prevDeltaPercent, -50);
    });

    test('prev window is the same elapsed stretch, not the full period',
        () {
      // Now Dec 16: previous side is Nov 1-16. Nov 20 must not count,
      // or a half-finished December reads as a collapse vs full Nov.
      final r = agg([
        e(localDate: '2026-11-10', recordedMs: 600000, completed: true),
        e(localDate: '2026-11-16', showId: 'edge', recordedMs: 100000),
        e(localDate: '2026-11-17', showId: 'late', recordedMs: 9000000,
            completed: true),
        e(localDate: '2026-11-30', showId: 'later', recordedMs: 9000000),
        e(localDate: '2026-12-16', showId: 'cur', recordedMs: 700000),
      ], period: StatsPeriod.month);
      expect(r.prevRecordedMs, 700000);
      expect(r.prevEpisodes, 1);
      expect(r.prevDeltaPercent, 0);
      // Year: now Jun 15 2026, previous side ends Jun 15 2025.
      final y = agg([
        e(localDate: '2025-06-15', recordedMs: 500000),
        e(localDate: '2025-06-16', showId: 'late', recordedMs: 9000000),
        e(localDate: '2025-12-31', showId: 'later', recordedMs: 9000000),
        e(localDate: '2026-06-01', showId: 'cur', recordedMs: 500000),
      ], period: StatsPeriod.year, now: DateTime(2026, 6, 15));
      expect(y.prevRecordedMs, 500000);
      expect(y.prevDeltaPercent, 0);
    });

    test('prev window clamps month-end and leap day', () {
      // Mar 31 vs February: whole Feb (28 days in 2026), nothing of Jan.
      final mar = agg([
        e(localDate: '2026-01-31', showId: 'jan', recordedMs: 9000000),
        e(localDate: '2026-02-28', recordedMs: 400000),
        e(localDate: '2026-03-31', showId: 'cur', recordedMs: 400000),
      ], period: StatsPeriod.month, now: DateTime(2026, 3, 31));
      expect(mar.prevRecordedMs, 400000);
      expect(mar.prevDeltaPercent, 0);
      // Mar 30 in a leap year: Feb 29 is inside the stretch.
      final leap = agg([
        e(localDate: '2028-02-29', recordedMs: 400000),
        e(localDate: '2028-03-30', showId: 'cur', recordedMs: 200000),
      ], period: StatsPeriod.month, now: DateTime(2028, 3, 30));
      expect(leap.prevRecordedMs, 400000);
      expect(leap.prevDeltaPercent, -50);
      // Year on Feb 29: previous side ends Feb 28 last year.
      final feb = agg([
        e(localDate: '2027-02-28', recordedMs: 400000),
        e(localDate: '2027-03-01', showId: 'late', recordedMs: 9000000),
        e(localDate: '2028-02-29', showId: 'cur', recordedMs: 400000),
      ], period: StatsPeriod.year, now: DateTime(2028, 2, 29));
      expect(feb.prevRecordedMs, 400000);
      expect(feb.prevDeltaPercent, 0);
      // Jan 31 vs December: full December stretch.
      final jan = agg([
        e(localDate: '2025-12-31', recordedMs: 400000),
        e(localDate: '2026-01-31', showId: 'cur', recordedMs: 400000),
      ], period: StatsPeriod.month, now: DateTime(2026, 1, 31));
      expect(jan.prevRecordedMs, 400000);
    });

    test('delta is null without a previous baseline; all has no prev', () {
      final month = agg([
        e(localDate: '2026-12-16', recordedMs: 600000),
      ], period: StatsPeriod.month);
      expect(month.prevRecordedMs, 0);
      expect(month.prevDeltaPercent, isNull);
      final all = agg([
        e(localDate: '2026-11-10', recordedMs: 600000),
        e(localDate: '2026-12-16', showId: 's2', recordedMs: 600000),
      ]);
      expect(all.prevRecordedMs, 0);
      expect(all.prevEstimatedMs, 0);
      expect(all.prevEpisodes, 0);
      expect(all.prevDeltaPercent, isNull);
    });

    test('trend: 6 calendar months across a year, explicit zeros', () {
      final rows = [
        e(localDate: '2026-08-15', showId: 'old', recordedMs: 9000000),
        e(localDate: '2026-09-15', recordedMs: 100000),
        e(localDate: '2027-01-15', showId: 's2', estimatedMs: 200000),
        e(localDate: '2027-02-01', showId: 's3', recordedMs: 300000),
      ];
      final r = agg(rows, now: DateTime(2027, 2, 10));
      expect(r.monthlyTrend.map((t) => t.yearMonth), [
        '2026-09', '2026-10', '2026-11', '2026-12', '2027-01', '2027-02',
      ]);
      expect(r.monthlyTrend.map((t) => t.recordedMs),
          [100000, 0, 0, 0, 0, 300000]);
      expect(r.monthlyTrend.map((t) => t.estimatedMs),
          [0, 0, 0, 0, 200000, 0]);
      // Trend ignores the selected period.
      final month = agg(rows,
          period: StatsPeriod.month, now: DateTime(2027, 2, 10));
      expect(month.recordedMs, 300000);
      expect(month.monthlyTrend.first.recordedMs, 100000);
    });
  });

  group('v2 kids gate (fail-closed)', () {
    List<LedgerEntry> gatedRows() => [
      e(localDate: '2026-12-16', title: 'Judul Aman',
          genres: const ['Action'], recordedMs: 600000, completed: true,
          isAdult: false),
      e(localDate: '2026-12-15', showId: 's2', title: 'Judul Dewasa',
          genres: const ['Rahasia'], recordedMs: 900000, completed: true,
          isAdult: true),
      e(localDate: '2026-12-15', showId: 's3', title: 'Judul Misterius',
          genres: const ['Misteri'], recordedMs: 900000, completed: true),
      e(localDate: '2026-12-14', showId: 's4', title: 'Judul Aman Lain',
          genres: const ['Action'], recordedMs: 600000, completed: true,
          isAdult: false),
      e(localDate: '2026-11-10', showId: 's5', title: 'Dewasa Lalu',
          recordedMs: 5000000, isAdult: true),
      e(localDate: '2026-11-11', showId: 's6', title: 'Aman Lalu',
          recordedMs: 600000, isAdult: false),
    ];

    test('adult and unknown rows leave every number, streak included', () {
      final r = agg(gatedRows(),
          period: StatsPeriod.month, kidsSafeOnly: true);
      expect(r.recordedMs, 1200000);
      expect(r.episodesFinished, 2);
      // Period-scoped deduped count: the November adult row is gated
      // out of prev/trend/streak but is not in this month's count.
      expect(r.excludedKidsEntries, 2);
      final all = agg(gatedRows(), kidsSafeOnly: true);
      expect(all.excludedKidsEntries, 3);
      expect(r.topTitles.map((t) => t.name),
          isNot(contains('Judul Dewasa')));
      expect(r.topTitles.map((t) => t.name),
          isNot(contains('Judul Misterius')));
      expect(r.topGenres.map((g) => g.name), ['Action']);
      // Dec 15 is fully gated out, so the streak cannot cross it.
      expect(r.currentStreak, 1);
      expect(r.longestStreak, 1);
      expect(r.busiestDay, '2026-12-14');
      expect(r.prevRecordedMs, 600000);
      final december = r.monthlyTrend.last;
      expect(december.yearMonth, '2026-12');
      expect(december.recordedMs, 1200000);
      expect(r.monthlyTrend[4].recordedMs, 600000);
    });

    test('gate is off by default; old callers are unchanged', () {
      final r = agg(gatedRows(), period: StatsPeriod.month);
      expect(r.recordedMs, 3000000);
      expect(r.excludedKidsEntries, 0);
    });

    test('conflicting duplicate pair is vetoed whole (false+true)', () {
      // Same date/kind/identity/unit, copies disagree: the clean copy
      // must not smuggle the title into Kids numbers or top titles.
      for (final rows in [
        [
          e(localDate: '2026-12-16', title: 'Judul Konflik',
              recordedMs: 600000, completed: true, isAdult: false),
          e(localDate: '2026-12-16', title: 'Judul Konflik',
              recordedMs: 900000, completed: true, isAdult: true),
        ],
        [
          e(localDate: '2026-12-16', title: 'Judul Konflik',
              recordedMs: 900000, completed: true, isAdult: true),
          e(localDate: '2026-12-16', title: 'Judul Konflik',
              recordedMs: 600000, completed: true, isAdult: false),
        ],
      ]) {
        final r = agg(rows, kidsSafeOnly: true);
        expect(r.recordedMs, 0);
        expect(r.episodesFinished, 0);
        expect(r.topTitles, isEmpty);
        expect(r.activeDays, 0);
        expect(r.currentStreak, 0);
        // One deduped row excluded, not two raw copies.
        expect(r.excludedKidsEntries, 1);
      }
      // Without the gate the pair still dedupes to max credit once.
      final open = agg([
        e(localDate: '2026-12-16', recordedMs: 600000, isAdult: false),
        e(localDate: '2026-12-16', recordedMs: 900000, isAdult: true),
      ]);
      expect(open.recordedMs, 900000);
      expect(open.excludedKidsEntries, 0);
    });

    test('false+null duplicate pair is not proven safe (vetoed)', () {
      final r = agg([
        e(localDate: '2026-12-16', title: 'Judul Ragu',
            recordedMs: 600000, completed: true, isAdult: false),
        e(localDate: '2026-12-16', title: 'Judul Ragu',
            recordedMs: 600000, completed: true),
        // A genuinely proven-safe title still counts.
        e(localDate: '2026-12-16', showId: 's2', title: 'Judul Aman',
            recordedMs: 300000, completed: true, isAdult: false),
        // And a false+false pair is proven safe.
        e(localDate: '2026-12-15', showId: 's3', title: 'Judul Pasangan',
            recordedMs: 300000, isAdult: false),
        e(localDate: '2026-12-15', showId: 's3', title: 'Judul Pasangan',
            recordedMs: 300000, isAdult: false),
      ], kidsSafeOnly: true);
      expect(r.recordedMs, 600000);
      expect(r.topTitles.map((t) => t.name),
          isNot(contains('Judul Ragu')));
      expect(r.topTitles.map((t) => t.name), contains('Judul Aman'));
      expect(r.topTitles.map((t) => t.name), contains('Judul Pasangan'));
      expect(r.excludedKidsEntries, 1);
    });

    test('adult evidence vetoes same identity on another unit/day', () {
      // Probe: the false and true rows are different deduped rows
      // (another unit, or another day), so the duplicate-pair merge
      // never sees the conflict — the cross-row veto must.
      for (final rows in [
        [
          e(localDate: '2026-12-16', unit: 'ep1', title: 'Judul Sama',
              recordedMs: 600000, completed: true, isAdult: false),
          e(localDate: '2026-12-16', unit: 'ep2', title: 'Judul Sama',
              recordedMs: 900000, completed: true, isAdult: true),
        ],
        [
          e(localDate: '2026-12-16', unit: 'ep1', title: 'Judul Sama',
              recordedMs: 600000, completed: true, isAdult: false),
          e(localDate: '2026-12-15', unit: 'ep1', title: 'Judul Sama',
              recordedMs: 900000, completed: true, isAdult: true),
        ],
      ]) {
        final withSafe = [
          ...rows,
          e(localDate: '2026-12-16', showId: 's2', title: 'Judul Aman',
              recordedMs: 300000, completed: true, isAdult: false),
        ];
        for (final input in [withSafe, withSafe.reversed.toList()]) {
          final r = agg(input, kidsSafeOnly: true);
          expect(r.recordedMs, 300000);
          expect(r.episodesFinished, 1);
          expect(r.topTitles.map((t) => t.name), ['Judul Aman']);
          // The adult row and the vetoed false row, both deduped.
          expect(r.excludedKidsEntries, 2);
        }
        // Non-Kids is unchanged: both rows count, title sums whole.
        final open = agg(withSafe);
        expect(open.recordedMs, 1800000);
        expect(open.topTitles.first.name, 'Judul Sama');
        expect(open.topTitles.first.recordedMs, 1500000);
        expect(open.excludedKidsEntries, 0);
      }
    });

    test('adult evidence vetoes a twin identity sharing externalKeys',
        () {
      // Probe: different identity (another source/id), same
      // external key — one title, so the clean twin leaks nothing.
      final r = agg([
        e(localDate: '2026-12-16', title: 'Kembar Aman',
            recordedMs: 600000, completed: true, isAdult: false,
            externalKeys: const ['mal:777']),
        e(localDate: '2026-12-15', sourceId: 'src2', showId: 's9',
            title: 'Kembar Dewasa', recordedMs: 900000, completed: true,
            isAdult: true, externalKeys: const ['mal:777']),
        e(localDate: '2026-12-16', showId: 's2', title: 'Judul Aman',
            recordedMs: 300000, completed: true, isAdult: false),
      ], kidsSafeOnly: true);
      expect(r.recordedMs, 300000);
      expect(r.episodesFinished, 1);
      expect(r.topTitles.map((t) => t.name), ['Judul Aman']);
      expect(r.excludedKidsEntries, 2);
    });

    test('veto spreads through a chain of shared external keys', () {
      // True --mal:1-- false --al:2-- false: a chain of shared
      // keys is still one title, so the far end is vetoed too.
      final r = agg([
        e(localDate: '2026-12-14', showId: 's9', title: 'Judul Rantai',
            recordedMs: 900000, completed: true, isAdult: true,
            externalKeys: const ['mal:1']),
        e(localDate: '2026-12-15', sourceId: 'src2', showId: 's8',
            title: 'Judul Rantai', recordedMs: 600000, completed: true,
            isAdult: false, externalKeys: const ['mal:1', 'al:2']),
        e(localDate: '2026-12-16', sourceId: 'src3', showId: 's7',
            title: 'Judul Rantai', recordedMs: 600000, completed: true,
            isAdult: false, externalKeys: const ['al:2']),
        e(localDate: '2026-12-16', showId: 's2', title: 'Judul Aman',
            recordedMs: 300000, completed: true, isAdult: false),
      ], kidsSafeOnly: true);
      expect(r.recordedMs, 300000);
      expect(r.topTitles.map((t) => t.name), ['Judul Aman']);
      expect(r.excludedKidsEntries, 3);
    });

    test('anonymous rows sharing externalKeys join the veto', () {
      // Probe: no identity at all, only the external key matches —
      // in both directions (anonymous false beside identified
      // true, and anonymous true beside identified false).
      final anonFalse = agg([
        e(localDate: '2026-12-16', showId: '', title: 'Anonim',
            recordedMs: 600000, isAdult: false,
            externalKeys: const ['mal:888']),
        e(localDate: '2026-12-15', showId: 's9', title: 'Judul Dewasa',
            recordedMs: 900000, completed: true, isAdult: true,
            externalKeys: const ['mal:888']),
        e(localDate: '2026-12-16', showId: 's2', title: 'Judul Aman',
            recordedMs: 300000, completed: true, isAdult: false),
      ], kidsSafeOnly: true);
      expect(anonFalse.recordedMs, 300000);
      expect(anonFalse.excludedKidsEntries, 2);

      final anonTrue = agg([
        e(localDate: '2026-12-15', showId: '', title: 'Anonim Dewasa',
            recordedMs: 900000, isAdult: true,
            externalKeys: const ['mal:999']),
        e(localDate: '2026-12-16', title: 'Judul Sama',
            recordedMs: 600000, completed: true, isAdult: false,
            externalKeys: const ['mal:999']),
        e(localDate: '2026-12-16', showId: 's2', title: 'Judul Aman',
            recordedMs: 300000, completed: true, isAdult: false),
      ], kidsSafeOnly: true);
      expect(anonTrue.recordedMs, 300000);
      expect(anonTrue.topTitles.map((t) => t.name), ['Judul Aman']);
      expect(anonTrue.excludedKidsEntries, 2);
    });

    test('false beside null on a different row is not vetoed', () {
      // Only proven-adult evidence vetoes across rows. Unknown on
      // another unit/day (or on a twin identity) gates its own row
      // but leaves the proven-safe row counting; the false+null
      // duplicate pair above stays vetoed by the merge.
      final sameIdentity = agg([
        e(localDate: '2026-12-16', unit: 'ep1', title: 'Judul Ragu',
            recordedMs: 600000, completed: true, isAdult: false),
        e(localDate: '2026-12-15', unit: 'ep2', title: 'Judul Ragu',
            recordedMs: 900000, completed: true),
      ], kidsSafeOnly: true);
      expect(sameIdentity.recordedMs, 600000);
      expect(sameIdentity.episodesFinished, 1);
      expect(sameIdentity.topTitles.map((t) => t.name), ['Judul Ragu']);
      expect(sameIdentity.excludedKidsEntries, 1);

      final twin = agg([
        e(localDate: '2026-12-16', title: 'Kembar Aman',
            recordedMs: 600000, completed: true, isAdult: false,
            externalKeys: const ['mal:555']),
        e(localDate: '2026-12-15', sourceId: 'src2', showId: 's9',
            title: 'Kembar Misterius', recordedMs: 900000,
            completed: true, externalKeys: const ['mal:555']),
      ], kidsSafeOnly: true);
      expect(twin.recordedMs, 600000);
      expect(twin.topTitles.map((t) => t.name), ['Kembar Aman']);
      expect(twin.excludedKidsEntries, 1);
    });

    test('vetoed false rows count in excluded, period-scoped', () {
      // Adult evidence outside the period still vetoes inside it,
      // but only the gated rows inside the period are counted.
      final rows = [
        e(localDate: '2026-11-10', unit: 'ep2', title: 'Judul Sama',
            recordedMs: 900000, completed: true, isAdult: true),
        e(localDate: '2026-12-16', unit: 'ep1', title: 'Judul Sama',
            recordedMs: 600000, completed: true, isAdult: false),
        e(localDate: '2026-12-16', showId: 's2', title: 'Judul Aman',
            recordedMs: 300000, completed: true, isAdult: false),
      ];
      final month =
          agg(rows, period: StatsPeriod.month, kidsSafeOnly: true);
      expect(month.recordedMs, 300000);
      expect(month.topTitles.map((t) => t.name), ['Judul Aman']);
      // Only December's vetoed false row; November's adult row is
      // gated everywhere but outside this period's count.
      expect(month.excludedKidsEntries, 1);
      expect(month.prevRecordedMs, 0);
      final all = agg(rows, kidsSafeOnly: true);
      expect(all.excludedKidsEntries, 2);

      // Reverse: December evidence vetoes November's false row in
      // the previous-period numbers, still counted once in period.
      final reversed = agg([
        e(localDate: '2026-11-10', unit: 'ep1', title: 'Judul Sama',
            recordedMs: 600000, completed: true, isAdult: false),
        e(localDate: '2026-12-16', unit: 'ep2', title: 'Judul Sama',
            recordedMs: 900000, completed: true, isAdult: true),
        e(localDate: '2026-12-16', showId: 's2', title: 'Judul Aman',
            recordedMs: 300000, completed: true, isAdult: false),
      ], period: StatsPeriod.month, kidsSafeOnly: true);
      expect(reversed.recordedMs, 300000);
      expect(reversed.prevRecordedMs, 0);
      expect(reversed.excludedKidsEntries, 1);
    });

    test('future and invalid adult rows are not counted as excluded', () {
      final r = agg([
        e(localDate: '2026-12-17', recordedMs: 900000, isAdult: true),
        e(localDate: '2026-12-16', showId: 's2', recordedMs: 900000,
            schemaVersion: 99, isAdult: true),
        e(localDate: '2026-12-16', showId: 's3', recordedMs: 600000,
            isAdult: false),
      ], kidsSafeOnly: true);
      expect(r.recordedMs, 600000);
      expect(r.excludedKidsEntries, 0);
      expect(r.invalidEntries, 1);
    });
  });

  test('v2 fields are permutation invariant', () {
    final rows = [
      e(localDate: '2026-11-10', recordedMs: 600000, completed: true,
          isAdult: false),
      e(localDate: '2026-12-14', showId: 's2', title: 'B',
          recordedMs: 300000, estimatedMs: 300000, isAdult: false),
      e(localDate: '2026-12-15', showId: 's3', title: 'C',
          recordedMs: 900000, isAdult: true),
      e(localDate: '2026-12-16', showId: 's4', title: 'D',
          recordedMs: 600000, completed: true, isAdult: false),
    ];
    StatsResult run(List<LedgerEntry> xs) =>
        agg(xs, period: StatsPeriod.month, kidsSafeOnly: true);
    final a = run(rows);
    for (final permuted in [
      rows.reversed.toList(),
      [...rows]..shuffle(Random(7)),
    ]) {
      final b = run(permuted);
      expect(b.busiestDay, a.busiestDay);
      expect(b.busiestDayMs, a.busiestDayMs);
      expect(b.favoriteWeekday, a.favoriteWeekday);
      expect(b.weekdayMs, a.weekdayMs);
      expect(b.averageMsPerActiveDay, a.averageMsPerActiveDay);
      expect(b.prevRecordedMs, a.prevRecordedMs);
      expect(b.prevDeltaPercent, a.prevDeltaPercent);
      expect(b.excludedKidsEntries, a.excludedKidsEntries);
      expect(
        b.monthlyTrend.map((t) => (t.yearMonth, t.recordedMs, t.estimatedMs)),
        a.monthlyTrend.map((t) => (t.yearMonth, t.recordedMs, t.estimatedMs)),
      );
    }
  });
}
