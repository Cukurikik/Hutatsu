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
);

StatsResult agg(
  List<LedgerEntry> xs, {
  String profileId = 'p1',
  StatsPeriod period = StatsPeriod.all,
  DateTime? now,
}) => aggregateStats(
  xs,
  profileId: profileId,
  period: period,
  nowLocal: now ?? DateTime(2026, 12, 16, 12),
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
}
