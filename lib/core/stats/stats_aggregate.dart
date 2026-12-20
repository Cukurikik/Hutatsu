/// Pure aggregation for personal statistics (ronde 67, pilihan 6).
///
/// This library is deliberately free of Flutter, Hive, and any network or
/// analytics import: statistics are computed on-device from the local
/// activity ledger only, and that privacy property is enforced by an
/// architecture test reading this file's imports.
///
/// Honesty rules locked here (see R67-CHECK-TEST):
///  * Recorded time and estimated time are separate buckets, never summed
///    into an unlabelled total. Units whose duration is unknown are counted
///    separately again.
///  * Legacy one-row-per-title history is a [LegacySummary] of its own and
///    is never merged into ledger numbers.
///  * Completed episodes/chapters are unique units; rewatching adds time,
///    not another completion.
///  * Rankings use [stableSorted] with a total-order tie-break chain, so
///    permuting the input cannot reshuffle a "top" list.
///  * Streaks use the stored local calendar date, never 24-hour deltas.
library;

import 'dart:convert';

import '../collections/stable_sort.dart';

enum StatsKind { watch, read }

enum StatsPeriod { month, year, all }

const Object _unset = Object();

/// One daily-aggregated ledger row: all credited activity for one unit
/// (episode/chapter) of one title on one local calendar day, one profile.
class LedgerEntry {
  const LedgerEntry({
    required this.profileId,
    required this.localDate,
    required this.kind,
    required this.sourceId,
    required this.showId,
    this.identityKey,
    this.unitKey,
    this.title = '',
    this.genres = const [],
    this.format = 'unknown',
    this.recordedMs = 0,
    this.estimatedMs = 0,
    this.unknownUnits = 0,
    this.pagesRead = 0,
    this.completed = false,
    this.isAdult,
    this.externalKeys = const [],
    this.schemaVersion = 1,
  });

  final String profileId;

  /// Local calendar date `yyyy-MM-dd` at the time of the activity. Stored,
  /// never recomputed, so travelling across time zones cannot move a day.
  final String localDate;
  final StatsKind kind;
  final String sourceId;
  final String showId;

  /// Canonical identity (see [statsIdentityKey]); null when the title has
  /// no usable id/url, in which case its time counts but it can never be a
  /// unique completed unit or a top title.
  final String? identityKey;
  final String? unitKey;
  final String title;
  final List<String> genres;

  /// anime/movie/manga/novel, or 'unknown' when the recording path did not
  /// know. Unknown is its own bucket, never silently dropped or promoted.
  final String format;
  final int recordedMs;
  final int estimatedMs;

  /// Completed units in this row whose duration could not be measured or
  /// estimated (e.g. seeking straight to the end).
  final int unknownUnits;
  final int pagesRead;
  final bool completed;

  /// Adult flag snapshot from the saved title at record time, or null
  /// when the recording path did not know it (every row written before
  /// this field existed, and any title that was not in My List). Null
  /// is NOT "safe": consumers that quote a ledger title (the
  /// "Because You…" seed reason) must fail closed on it for Kids /
  /// adult-metadata-off profiles. Only an explicit false is proof the
  /// catalogue did not mark the title adult, the same proof a library
  /// seed carries.
  final bool? isAdult;

  /// Cross-source identity keys snapshot (`mal:<n>`, `al:<n>`,
  /// `tmdb:<movie|tv>:<n>`, `imdb:<id>`) from the saved title at
  /// record time, so a finished ledger title can exclude its twin
  /// under another source. Empty when unknown (legacy rows); the
  /// canonical id spelled in [showId]/[identityKey] is still parsed
  /// by the consumer for those.
  final List<String> externalKeys;
  final int schemaVersion;

  int get totalMs => recordedMs + estimatedMs;

  bool get isValid =>
      schemaVersion == 1 &&
      isValidLocalDate(localDate) &&
      recordedMs >= 0 &&
      estimatedMs >= 0 &&
      unknownUnits >= 0 &&
      pagesRead >= 0;

  LedgerEntry copyWith({
    String? title,
    List<String>? genres,
    String? format,
    int? recordedMs,
    int? estimatedMs,
    int? unknownUnits,
    int? pagesRead,
    bool? completed,
    Object? isAdult = _unset,
    List<String>? externalKeys,
  }) => LedgerEntry(
    profileId: profileId,
    localDate: localDate,
    kind: kind,
    sourceId: sourceId,
    showId: showId,
    identityKey: identityKey,
    unitKey: unitKey,
    title: title ?? this.title,
    genres: genres ?? this.genres,
    format: format ?? this.format,
    recordedMs: recordedMs ?? this.recordedMs,
    estimatedMs: estimatedMs ?? this.estimatedMs,
    unknownUnits: unknownUnits ?? this.unknownUnits,
    pagesRead: pagesRead ?? this.pagesRead,
    completed: completed ?? this.completed,
    isAdult: identical(isAdult, _unset) ? this.isAdult : isAdult as bool?,
    externalKeys: externalKeys ?? this.externalKeys,
    schemaVersion: schemaVersion,
  );

  Map<String, dynamic> toMap() => {
    'profileId': profileId,
    'localDate': localDate,
    'kind': kind.name,
    'sourceId': sourceId,
    'showId': showId,
    'identityKey': identityKey,
    'unitKey': unitKey,
    'title': title,
    'genres': genres,
    'format': format,
    'recordedMs': recordedMs,
    'estimatedMs': estimatedMs,
    'unknownUnits': unknownUnits,
    'pagesRead': pagesRead,
    'completed': completed,
    'isAdult': isAdult,
    'externalKeys': externalKeys,
    'schemaVersion': schemaVersion,
  };

  /// Defensive decode: a corrupt or future-schema row returns null so the
  /// caller can count it as invalid instead of crashing the screen.
  static LedgerEntry? fromMap(Map<dynamic, dynamic> m) {
    try {
      final kind = StatsKind.values.firstWhere(
        (k) => k.name == m['kind'],
        orElse: () => throw const FormatException('kind'),
      );
      final entry = LedgerEntry(
        profileId: '${m['profileId'] ?? ''}',
        localDate: '${m['localDate'] ?? ''}',
        kind: kind,
        sourceId: '${m['sourceId'] ?? ''}',
        showId: '${m['showId'] ?? ''}',
        identityKey: m['identityKey'] as String?,
        unitKey: m['unitKey'] as String?,
        title: '${m['title'] ?? ''}',
        genres: [
          for (final g in (m['genres'] as List? ?? const [])) '$g',
        ],
        format: '${m['format'] ?? 'unknown'}',
        recordedMs: (m['recordedMs'] as num? ?? 0).toInt(),
        estimatedMs: (m['estimatedMs'] as num? ?? 0).toInt(),
        unknownUnits: (m['unknownUnits'] as num? ?? 0).toInt(),
        pagesRead: (m['pagesRead'] as num? ?? 0).toInt(),
        completed: m['completed'] == true,
        // Absent reads as unknown (null), never safe. A wrong-typed
        // truthy value ('true', 1, 'yes', 'adult') is still adult
        // evidence — fail-closed — while a wrong-typed 'false'
        // proves nothing and stays unknown: only a real bool false
        // is adult-safe proof.
        isAdult: _ledgerAdultFlag(m['isAdult']),
        externalKeys: [
          for (final k in (m['externalKeys'] as List? ?? const []))
            if (k is String && k.isNotEmpty) k,
        ],
        schemaVersion: (m['schemaVersion'] as num? ?? 0).toInt(),
      );
      return entry.isValid && entry.profileId.isNotEmpty ? entry : null;
    } catch (_) {
      return null;
    }
  }
}

/// Adult flag decode, fail-closed. A real bool is read as-is; only
/// a real `false` is adult-safe proof. A wrong-typed truthy value
/// (`1`, `'yes'`, `'adult'`, `'1'`, `'on'`, any other present
/// non-empty claim) is adult evidence: it vetoes the clean copy
/// for Kids / adult-off instead of evaporating into unknown.
/// Recognized false/unknown spellings (`'false'`, `'no'`, `0`,
/// `'unknown'`) stay unknown — they prove nothing either way, so
/// the row still cannot seed Kids, it just does not veto.
bool? _ledgerAdultFlag(Object? raw) {
  if (raw is bool) return raw;
  if (raw == null) return null;
  if (raw is num) return raw != 0 ? true : null;
  if (raw is String) {
    final value = raw.trim().toLowerCase();
    if (value.isEmpty) return null;
    const unknown = {
      'false', 'no', 'n', 'f', '0', 'off', 'unknown', 'null', 'none',
      'n/a', 'na', 'safe', 'white',
    };
    return unknown.contains(value) ? null : true;
  }
  // Any other present wrong-typed value is a claim we cannot read
  // as safe; suppression is the fail-closed direction.
  return true;
}

/// Merging two adult snapshots of the same title: an explicit true
/// anywhere wins (a later false cannot un-mark it), an explicit false
/// is proof only when nothing says true, and unknown stays unknown.
bool? mergeLedgerAdult(bool? a, bool? b) {
  if (a == true || b == true) return true;
  if (a == false || b == false) return false;
  return null;
}

/// Canonical title identity, mirroring `MediaItem.identityKey` (R63):
/// `(sourceId, catalogueKind, 'id:<id>' | 'url:<url>')`, JSON-encoded so a
/// separator inside an id can never forge a collision. Null when both id
/// and url are empty.
String? statsIdentityKey({
  required String sourceId,
  required String showId,
  String? showUrl,
  String typeName = '',
}) {
  final url = showUrl ?? '';
  if (showId.isEmpty && url.isEmpty) return null;
  var catalogueKind = '';
  if (sourceId == 'zm') {
    catalogueKind = typeName;
    const prefix = 'zm://';
    if (url.startsWith(prefix)) {
      final rest = url.substring(prefix.length);
      final slash = rest.indexOf('/');
      if (slash > 0) catalogueKind = rest.substring(0, slash);
    }
  }
  return jsonEncode([
    sourceId,
    catalogueKind,
    showId.isNotEmpty ? 'id:$showId' : 'url:$url',
  ]);
}

bool isValidLocalDate(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (m == null) return false;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return false;
  final dt = DateTime.utc(y, mo, d);
  return dt.year == y && dt.month == mo && dt.day == d;
}

String localDateOf(DateTime local) =>
    '${local.year.toString().padLeft(4, '0')}-'
    '${local.month.toString().padLeft(2, '0')}-'
    '${local.day.toString().padLeft(2, '0')}';

/// Calendar arithmetic on `yyyy-MM-dd` strings (UTC noon-free: pure date).
String shiftLocalDate(String date, int days) {
  final p = date.split('-');
  final dt = DateTime.utc(
    int.parse(p[0]),
    int.parse(p[1]),
    int.parse(p[2]) + days,
  );
  return localDateOf(dt);
}

/// Half-open `[start, end)` local-date range for a Wrapped period.
(String, String) statsPeriodRange(StatsPeriod period, DateTime nowLocal) {
  final today = localDateOf(nowLocal);
  return switch (period) {
    StatsPeriod.month => (
      '${today.substring(0, 7)}-01',
      localDateOf(DateTime.utc(nowLocal.year, nowLocal.month + 1, 1)),
    ),
    StatsPeriod.year => (
      '${nowLocal.year.toString().padLeft(4, '0')}-01-01',
      '${(nowLocal.year + 1).toString().padLeft(4, '0')}-01-01',
    ),
    StatsPeriod.all => ('0000-01-01', shiftLocalDate(today, 1)),
  };
}

class RankedStat {
  const RankedStat({
    required this.key,
    required this.name,
    required this.recordedMs,
    required this.estimatedMs,
    required this.completedUnits,
  });
  final String key;
  final String name;
  final int recordedMs;
  final int estimatedMs;
  final int completedUnits;
}

/// Pre-ledger history, kept strictly separate: how many titles were ever
/// touched before recording started. No minutes, streak, or genre is ever
/// derived from one-row-per-title history.
class LegacySummary {
  const LegacySummary({
    this.watchTitles = 0,
    this.mangaTitles = 0,
    this.novelTitles = 0,
  });
  final int watchTitles;
  final int mangaTitles;
  final int novelTitles;
  int get readTitles => mangaTitles + novelTitles;
  bool get isEmpty => watchTitles == 0 && readTitles == 0;
}

/// One calendar month of the 6-month trend: recorded and estimated
/// stay separate buckets, and a month with no credited time is an
/// explicit zero point, never skipped.
class MonthlyTrendPoint {
  const MonthlyTrendPoint({
    required this.year,
    required this.month,
    required this.recordedMs,
    required this.estimatedMs,
  });
  final int year;
  final int month;
  final int recordedMs;
  final int estimatedMs;
  int get totalMs => recordedMs + estimatedMs;
  String get yearMonth =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
}

class StatsDay {
  const StatsDay({
    required this.localDate,
    required this.recordedMs,
    required this.estimatedMs,
    required this.active,
  });

  final String localDate;
  final int recordedMs;
  final int estimatedMs;
  final bool active;

  int get totalMs => recordedMs + estimatedMs;
}

class StatsResult {

  const StatsResult({
    required this.period,
    required this.recordedMs,
    required this.estimatedMs,
    required this.unknownUnits,
    required this.episodesFinished,
    required this.chaptersFinished,
    required this.pagesRead,
    required this.topGenres,
    required this.genreKnownMs,
    required this.genreUnknownMs,
    required this.topFormats,
    required this.formatUnknownMs,
    required this.topTitles,
    required this.activeDays,
    required this.currentStreak,
    required this.longestStreak,
    required this.invalidEntries,
    required this.entryCount,
    this.busiestDay,
    this.busiestDayMs = 0,
    this.busiestDayRecordedMs = 0,
    this.busiestDayEstimatedMs = 0,
    this.favoriteWeekday,
    this.weekdayMs = const [0, 0, 0, 0, 0, 0, 0],
    this.favoriteWeekdayRecordedMs = 0,
    this.favoriteWeekdayEstimatedMs = 0,
    this.averageMsPerActiveDay = 0,
    this.averageRecordedMsPerActiveDay = 0,
    this.averageEstimatedMsPerActiveDay = 0,
    this.prevRecordedMs = 0,
    this.prevEstimatedMs = 0,
    this.prevEpisodes = 0,
    this.prevChapters = 0,
    this.prevDeltaPercent,
    this.monthlyTrend = const [],
    this.excludedKidsEntries = 0,
    this.daily = const [],
  });

  final StatsPeriod period;
  final List<StatsDay> daily;

  /// Measured time only. [estimatedMs] is a separate, labelled bucket and
  /// [unknownUnits] completed units have no duration at all.
  final int recordedMs;
  final int estimatedMs;
  final int unknownUnits;
  final int episodesFinished;
  final int chaptersFinished;
  final int pagesRead;
  final List<RankedStat> topGenres;

  /// Coverage honesty: how much credited time carried a known genre vs not.
  final int genreKnownMs;
  final int genreUnknownMs;
  final List<RankedStat> topFormats;
  final int formatUnknownMs;
  final List<RankedStat> topTitles;
  final int activeDays;

  /// Streaks are all-time (since recording started), not period-scoped.
  final int currentStreak;
  final int longestStreak;
  final int invalidEntries;
  final int entryCount;

  /// Period-scoped v2 numbers. [busiestDay] is a local `yyyy-MM-dd`
  /// date with the highest credited total (recorded + estimated) in
  /// the period, earliest date on a tie, null when nothing was
  /// credited. The recorded/estimated split rides alongside so the UI
  /// labels each bucket instead of showing an unlabelled sum.
  final String? busiestDay;
  final int busiestDayMs;
  final int busiestDayRecordedMs;
  final int busiestDayEstimatedMs;

  /// Weekday 1-7 (Monday-Sunday) with the highest credited total in
  /// the period, smallest weekday on a tie, null when nothing was
  /// credited. [weekdayMs] holds the total per weekday, Monday first.
  final int? favoriteWeekday;
  final List<int> weekdayMs;
  final int favoriteWeekdayRecordedMs;
  final int favoriteWeekdayEstimatedMs;

  /// Credited total per active day in the period (0 when there is no
  /// active day), with the recorded/estimated split alongside. The
  /// numerator is only the time credited on active days themselves:
  /// a sub-threshold day's minutes never inflate the average of the
  /// days that did count as active.
  final double averageMsPerActiveDay;
  final double averageRecordedMsPerActiveDay;
  final double averageEstimatedMsPerActiveDay;

  /// The same elapsed stretch of the previous calendar period
  /// (previous month days 1..today's day-of-month, clamped to that
  /// month's length; previous year Jan 1..today's date, Feb 29
  /// clamped to Feb 28) for month and year periods; all zero with a
  /// null delta for all-time. Comparing a half-finished current
  /// period against a full previous one would invent a collapse, so
  /// both sides cover the same stretch so far. [prevDeltaPercent]
  /// compares recorded + estimated totals and is
  /// null when the previous total is 0: no baseline, no invented
  /// percentage.
  final int prevRecordedMs;
  final int prevEstimatedMs;
  final int prevEpisodes;
  final int prevChapters;
  final double? prevDeltaPercent;

  /// Last 6 calendar months including the current one, oldest first,
  /// from every valid row of the profile (not just the period).
  final List<MonthlyTrendPoint> monthlyTrend;

  /// Deduped rows dropped by the Kids gate — adult or unknown
  /// adult flag after duplicate merging, plus proven-safe rows
  /// vetoed by adult evidence for the same title on another row —
  /// whose date falls inside the selected period, when
  /// [aggregateStats] ran with kidsSafeOnly.
  /// Period-scoped and deduped, never a raw cross-period duplicate
  /// count. Count only: their titles and genres never reach any
  /// other field.
  final int excludedKidsEntries;

  bool get isEmpty => entryCount == 0;
  int get totalMs => recordedMs + estimatedMs;
  double get genreCoverage =>
      totalMs == 0 ? 0 : genreKnownMs / totalMs;
}

/// Minimum credited time for a day to count as active (a completed unit
/// also activates the day on its own).
const int kStatsActiveDayMs = 60000;

Comparator<RankedStat> _rankedOrder = ((RankedStat a, RankedStat b) =>
        b.recordedMs.compareTo(a.recordedMs))
    .thenByDescending((r) => r.estimatedMs)
    .thenByDescending((r) => r.completedUnits)
    .thenBy((r) => r.name.trim().toLowerCase())
    .thenBy((r) => r.key);

/// Aggregates [entries] for exactly one [profileId] and [period].
/// Pure: the input is not mutated and permuting it changes nothing.
///
/// With [kidsSafeOnly], only rows proven non-adult (`isAdult == false`)
/// count toward any number, streaks and trend included. Dedupe runs
/// FIRST and the gate second: a duplicate pair (same date, kind,
/// identity, unit) whose copies disagree — false+true or false+null —
/// is not proven safe and the whole merged row is gated out, so a
/// clean copy can never smuggle its conflicting twin's title into a
/// Kids top list. Adult evidence also vetoes ACROSS deduped rows:
/// every deduped row proven adult (`isAdult == true`) seeds a veto
/// set of its identity key and external keys, and any row sharing
/// one of those keys — same identity on another unit/day, a twin
/// under another identity with a shared external key, an anonymous
/// row carrying the same external key — is gated out whole, however
/// clean its own snapshot says it is. Unknown (null) never seeds a
/// veto across rows: a false row beside a null row of the same
/// title on a different unit/day still counts; only the false+null
/// duplicate pair itself is vetoed, by the merge above. Unknown is
/// never read as safe.
StatsResult aggregateStats(
  List<LedgerEntry> entries, {
  required String profileId,
  required StatsPeriod period,
  required DateTime nowLocal,
  int invalidEntries = 0,
  bool kidsSafeOnly = false,
}) {
  if (profileId.isEmpty) {
    throw ArgumentError.value(profileId, 'profileId', 'must not be empty');
  }
  final today = localDateOf(nowLocal);
  final (start, end) = statsPeriodRange(period, nowLocal);
  var invalid = invalidEntries;

  // Validate, scope to the profile, drop future-dated rows (a wrong device
  // clock must not invent tomorrow's streak), then merge duplicate daily
  // rows for the same unit by taking the largest credit — a re-flush of
  // the same segment is a correction, never a second helping.
  final merged = <String, LedgerEntry>{};
  final anonymous = <LedgerEntry>[];
  for (final e in entries) {
    if (e.profileId != profileId) continue;
    if (!e.isValid) {
      invalid++;
      continue;
    }
    if (e.localDate.compareTo(today) > 0) continue;
    final identity = e.identityKey;
    if (identity == null) {
      anonymous.add(e);
      continue;
    }
    final key =
        '${e.localDate}|${e.kind.name}|$identity|${e.unitKey ?? ''}';
    final prev = merged[key];
    merged[key] = prev == null ? e : _mergeDuplicate(prev, e);
  }
  // Deduped rows for every day (streaks) and for the period (the rest):
  // a duplicate daily row must not double-count anywhere, including the
  // active-day threshold. The Kids gate runs on these deduped rows:
  // _mergeDuplicate only keeps isAdult == false when EVERY copy said
  // false, so a conflicting duplicate pair is vetoed as a whole, and
  // _kidsVetoedRows spreads proven-adult evidence across rows that
  // share an identity or external key, so a clean snapshot of the
  // same title on another unit/day (or its twin under another
  // source) cannot leak into Kids numbers or top titles.
  final dedupedRows = [...merged.values, ...anonymous];
  final vetoedRows =
      kidsSafeOnly ? _kidsVetoedRows(dedupedRows) : const <int>{};
  bool kidsSafe(int index, LedgerEntry e) =>
      e.isAdult == false && !vetoedRows.contains(index);
  final allRows = kidsSafeOnly
      ? [
          for (var i = 0; i < dedupedRows.length; i++)
            if (kidsSafe(i, dedupedRows[i])) dedupedRows[i],
        ]
      : dedupedRows;
  // Honest count for the note on screen: deduped gated rows inside
  // the selected period only, not raw duplicates across all time.
  // A false row vetoed by adult evidence elsewhere counts here too:
  // it was dropped by the gate inside this period.
  var excludedKidsEntries = 0;
  if (kidsSafeOnly) {
    for (var i = 0; i < dedupedRows.length; i++) {
      final e = dedupedRows[i];
      if (!kidsSafe(i, e) &&
          e.localDate.compareTo(start) >= 0 &&
          e.localDate.compareTo(end) < 0) {
        excludedKidsEntries++;
      }
    }
  }
  final rows = [
    for (final e in allRows)
      if (e.localDate.compareTo(start) >= 0 &&
          e.localDate.compareTo(end) < 0)
        e,
  ];

  var recordedMs = 0;
  var estimatedMs = 0;
  final unknownUnitIds = <String>{};
  var anonymousUnknownUnits = 0;
  var pagesRead = 0;
  final completedUnits = <String>{};
  final genreAgg = <String, _Agg>{};
  final formatAgg = <String, _Agg>{};
  final titleAgg = <String, _Agg>{};
  final titleLatestDate = <String, String>{};
  var genreKnownMs = 0;
  var genreUnknownMs = 0;
  var formatUnknownMs = 0;
  final periodDayMs = <String, int>{};
  final periodDayRecordedMs = <String, int>{};
  final periodDayEstimatedMs = <String, int>{};
  final periodDayCompleted = <String>{};
  final weekdayMs = List<int>.filled(7, 0);
  final weekdayRecordedMs = List<int>.filled(7, 0);
  final weekdayEstimatedMs = List<int>.filled(7, 0);

  for (final e in rows) {
    recordedMs += e.recordedMs;
    estimatedMs += e.estimatedMs;
    if (e.unknownUnits > 0) {
      // Unique per unit across days and duplicate rows; only rows with
      // no usable unit identity fall back to their raw count.
      if (e.identityKey != null && (e.unitKey ?? '').isNotEmpty) {
        unknownUnitIds.add('${e.kind.name}|${e.identityKey}|${e.unitKey}');
      } else {
        anonymousUnknownUnits += e.unknownUnits;
      }
    }
    pagesRead += e.pagesRead;
    periodDayMs[e.localDate] = (periodDayMs[e.localDate] ?? 0) + e.totalMs;
    periodDayRecordedMs[e.localDate] =
        (periodDayRecordedMs[e.localDate] ?? 0) + e.recordedMs;
    periodDayEstimatedMs[e.localDate] =
        (periodDayEstimatedMs[e.localDate] ?? 0) + e.estimatedMs;
    final weekdayIndex =
        DateTime.utc(
          int.parse(e.localDate.substring(0, 4)),
          int.parse(e.localDate.substring(5, 7)),
          int.parse(e.localDate.substring(8, 10)),
        ).weekday -
        1;
    weekdayMs[weekdayIndex] += e.totalMs;
    weekdayRecordedMs[weekdayIndex] += e.recordedMs;
    weekdayEstimatedMs[weekdayIndex] += e.estimatedMs;
    if (e.completed) periodDayCompleted.add(e.localDate);
    final unitId =
        (e.completed && e.identityKey != null && (e.unitKey ?? '').isNotEmpty)
        ? '${e.kind.name}|${e.identityKey}|${e.unitKey}'
        : null;
    if (unitId != null) completedUnits.add(unitId);

    // Genre: full attribution to each genre, duplicates within one entry
    // counted once (trim + case-fold), synonyms never merged.
    final seenGenres = <String>{};
    var creditedGenre = false;
    for (final raw in e.genres) {
      final name = raw.trim();
      if (name.isEmpty) continue;
      final norm = name.toLowerCase();
      if (!seenGenres.add(norm)) continue;
      creditedGenre = true;
      final agg = genreAgg.putIfAbsent(norm, () => _Agg(name));
      agg.recordedMs += e.recordedMs;
      agg.estimatedMs += e.estimatedMs;
      if (unitId != null) agg.units.add(unitId);
    }
    if (creditedGenre) {
      genreKnownMs += e.totalMs;
    } else {
      genreUnknownMs += e.totalMs;
    }

    final format = e.format.trim().toLowerCase();
    if (format.isEmpty || format == 'unknown') {
      formatUnknownMs += e.totalMs;
    } else {
      final agg = formatAgg.putIfAbsent(format, () => _Agg(format));
      agg.recordedMs += e.recordedMs;
      agg.estimatedMs += e.estimatedMs;
      if (unitId != null) agg.units.add(unitId);
    }

    final identity = e.identityKey;
    if (identity != null) {
      final agg = titleAgg.putIfAbsent(identity, () => _Agg(e.title));
      agg.recordedMs += e.recordedMs;
      agg.estimatedMs += e.estimatedMs;
      if (unitId != null) agg.units.add(unitId);
      final latest = titleLatestDate[identity];
      if (latest == null ||
          e.localDate.compareTo(latest) > 0 ||
          (e.localDate == latest &&
              e.title.isNotEmpty &&
              (agg.name.isEmpty || e.title.compareTo(agg.name) < 0))) {
        titleLatestDate[identity] = e.localDate;
        if (e.title.isNotEmpty) agg.name = e.title;
      }
    }
  }

  // Zero-ms entries (a completion with unknown duration and no credited
  // time) are never crowned top genre/format/title.
  List<RankedStat> ranked(Map<String, _Agg> map) => stableSorted(
    [
      for (final entry in map.entries)
        if (entry.value.recordedMs + entry.value.estimatedMs > 0)
          RankedStat(
            key: entry.key,
            name: entry.value.name,
            recordedMs: entry.value.recordedMs,
            estimatedMs: entry.value.estimatedMs,
            completedUnits: entry.value.units.length,
          ),
    ],
    _rankedOrder,
  );

  // Streaks over every valid day up to today, whatever the period.
  final dayMs = <String, int>{};
  final dayCompleted = <String>{};
  for (final e in allRows) {
    dayMs[e.localDate] = (dayMs[e.localDate] ?? 0) + e.totalMs;
    if (e.completed) dayCompleted.add(e.localDate);
  }
  final activeDaysAll = <String>{
    for (final d in dayMs.keys)
      if (dayMs[d]! >= kStatsActiveDayMs || dayCompleted.contains(d)) d,
  };
  var longest = 0;
  var run = 0;
  String? prevDay;
  for (final day in stableSorted(activeDaysAll.toList())) {
    run = (prevDay != null && shiftLocalDate(prevDay, 1) == day)
        ? run + 1
        : 1;
    if (run > longest) longest = run;
    prevDay = day;
  }
  // Grace for the current day: yesterday active + today not yet = alive.
  var current = 0;
  var cursor = activeDaysAll.contains(today)
      ? today
      : shiftLocalDate(today, -1);
  while (activeDaysAll.contains(cursor)) {
    current++;
    cursor = shiftLocalDate(cursor, -1);
  }

  final activeDaySet = <String>{
    for (final d in periodDayMs.keys)
      if (periodDayMs[d]! >= kStatsActiveDayMs ||
          periodDayCompleted.contains(d))
        d,
  };
  final activeDays = activeDaySet.length;
  // Average numerator: only time credited on active days. A
  // sub-threshold day (under a minute, no completion) is not an
  // active day, so its minutes must not raise the per-active-day
  // average either.
  var activeRecordedMs = 0;
  var activeEstimatedMs = 0;
  for (final d in activeDaySet) {
    activeRecordedMs += periodDayRecordedMs[d] ?? 0;
    activeEstimatedMs += periodDayEstimatedMs[d] ?? 0;
  }

  // Busiest day in the period: highest credited total, earliest date
  // wins a tie (sorted iteration, strict improvement only).
  String? busiestDay;
  var busiestDayMs = 0;
  for (final day in stableSorted(periodDayMs.keys.toList())) {
    final ms = periodDayMs[day]!;
    if (ms > busiestDayMs) {
      busiestDayMs = ms;
      busiestDay = day;
    }
  }

  // Favorite weekday: highest credited total, smallest weekday wins
  // a tie (Monday-first iteration, strict improvement only).
  int? favoriteWeekday;
  var favoriteWeekdayMs = 0;
  for (var i = 0; i < 7; i++) {
    if (weekdayMs[i] > favoriteWeekdayMs) {
      favoriteWeekdayMs = weekdayMs[i];
      favoriteWeekday = i + 1;
    }
  }

  // Same elapsed stretch of the previous calendar period, same
  // deduped rows. The current side only ever holds rows up to today
  // (future rows were dropped above), so the previous side is cut
  // at the same day-of-month / date instead of running to its full
  // end: Dec 1-16 compares with Nov 1-16, never with all of
  // November. Month-end clamps to the previous month's length
  // (Mar 31 -> Feb 28/29) and Feb 29 clamps to Feb 28 last year.
  // All-time has no previous period and never invents a delta.
  var prevRecordedMs = 0;
  var prevEstimatedMs = 0;
  var prevEpisodes = 0;
  var prevChapters = 0;
  double? prevDeltaPercent;
  if (period != StatsPeriod.all) {
    final (prevStart, prevEnd) = switch (period) {
      StatsPeriod.month => () {
        final prevMonth = DateTime.utc(nowLocal.year, nowLocal.month - 1, 1);
        final prevMonthDays = DateTime.utc(
          nowLocal.year,
          nowLocal.month,
          0,
        ).day;
        final elapsedDay = nowLocal.day < prevMonthDays
            ? nowLocal.day
            : prevMonthDays;
        return (
          localDateOf(prevMonth),
          shiftLocalDate(
            localDateOf(
              DateTime.utc(prevMonth.year, prevMonth.month, elapsedDay),
            ),
            1,
          ),
        );
      }(),
      StatsPeriod.year => () {
        final prevYear = nowLocal.year - 1;
        final prevMonthDays = DateTime.utc(
          prevYear,
          nowLocal.month + 1,
          0,
        ).day;
        final elapsedDay = nowLocal.day < prevMonthDays
            ? nowLocal.day
            : prevMonthDays;
        return (
          '${prevYear.toString().padLeft(4, '0')}-01-01',
          shiftLocalDate(
            localDateOf(DateTime.utc(prevYear, nowLocal.month, elapsedDay)),
            1,
          ),
        );
      }(),
      StatsPeriod.all => (start, start),
    };
    final prevUnits = <String>{};
    for (final e in allRows) {
      if (e.localDate.compareTo(prevStart) < 0 ||
          e.localDate.compareTo(prevEnd) >= 0) {
        continue;
      }
      prevRecordedMs += e.recordedMs;
      prevEstimatedMs += e.estimatedMs;
      if (e.completed &&
          e.identityKey != null &&
          (e.unitKey ?? '').isNotEmpty) {
        prevUnits.add('${e.kind.name}|${e.identityKey}|${e.unitKey}');
      }
    }
    prevEpisodes = prevUnits.where((u) => u.startsWith('watch|')).length;
    prevChapters = prevUnits.where((u) => u.startsWith('read|')).length;
    final prevTotalMs = prevRecordedMs + prevEstimatedMs;
    if (prevTotalMs > 0) {
      prevDeltaPercent =
          (recordedMs + estimatedMs - prevTotalMs) / prevTotalMs * 100;
    }
  }

  // 6-month trend from every valid row of the profile, whatever the
  // selected period; months without credited time are explicit zeros.
  final monthRecordedMs = <String, int>{};
  final monthEstimatedMs = <String, int>{};
  for (final e in allRows) {
    final month = e.localDate.substring(0, 7);
    monthRecordedMs[month] = (monthRecordedMs[month] ?? 0) + e.recordedMs;
    monthEstimatedMs[month] = (monthEstimatedMs[month] ?? 0) + e.estimatedMs;
  }
  final monthlyTrend = <MonthlyTrendPoint>[
    for (var offset = 5; offset >= 0; offset--)
      () {
        final dt = DateTime.utc(nowLocal.year, nowLocal.month - offset, 1);
        final key =
            '${dt.year.toString().padLeft(4, '0')}-'
            '${dt.month.toString().padLeft(2, '0')}';
        return MonthlyTrendPoint(
          year: dt.year,
          month: dt.month,
          recordedMs: monthRecordedMs[key] ?? 0,
          estimatedMs: monthEstimatedMs[key] ?? 0,
        );
      }(),
  ];

  return StatsResult(
    period: period,
    recordedMs: recordedMs,
    estimatedMs: estimatedMs,
    unknownUnits: unknownUnitIds.length + anonymousUnknownUnits,
    episodesFinished: completedUnits
        .where((u) => u.startsWith('watch|'))
        .length,
    chaptersFinished: completedUnits
        .where((u) => u.startsWith('read|'))
        .length,
    pagesRead: pagesRead,
    topGenres: ranked(genreAgg),
    genreKnownMs: genreKnownMs,
    genreUnknownMs: genreUnknownMs,
    topFormats: ranked(formatAgg),
    formatUnknownMs: formatUnknownMs,
    topTitles: ranked(titleAgg),
    activeDays: activeDays,
    currentStreak: current,
    longestStreak: longest,
    invalidEntries: invalid,
    entryCount: rows.length,
    daily: [
      for (final date in (periodDayMs.keys.toList()..sort()))
        StatsDay(
          localDate: date,
          recordedMs: periodDayRecordedMs[date] ?? 0,
          estimatedMs: periodDayEstimatedMs[date] ?? 0,
          active:
              periodDayMs[date]! >= kStatsActiveDayMs ||
              periodDayCompleted.contains(date),
        ),
    ],
    busiestDay: busiestDay,
    busiestDayMs: busiestDayMs,
    busiestDayRecordedMs: busiestDay == null
        ? 0
        : periodDayRecordedMs[busiestDay] ?? 0,
    busiestDayEstimatedMs: busiestDay == null
        ? 0
        : periodDayEstimatedMs[busiestDay] ?? 0,
    favoriteWeekday: favoriteWeekday,
    weekdayMs: List.unmodifiable(weekdayMs),
    favoriteWeekdayRecordedMs: favoriteWeekday == null
        ? 0
        : weekdayRecordedMs[favoriteWeekday - 1],
    favoriteWeekdayEstimatedMs: favoriteWeekday == null
        ? 0
        : weekdayEstimatedMs[favoriteWeekday - 1],
    averageMsPerActiveDay: activeDays == 0
        ? 0
        : (activeRecordedMs + activeEstimatedMs) / activeDays,
    averageRecordedMsPerActiveDay: activeDays == 0
        ? 0
        : activeRecordedMs / activeDays,
    averageEstimatedMsPerActiveDay: activeDays == 0
        ? 0
        : activeEstimatedMs / activeDays,
    prevRecordedMs: prevRecordedMs,
    prevEstimatedMs: prevEstimatedMs,
    prevEpisodes: prevEpisodes,
    prevChapters: prevChapters,
    prevDeltaPercent: prevDeltaPercent,
    monthlyTrend: monthlyTrend,
    excludedKidsEntries: excludedKidsEntries,
  );
}

class _Agg {
  _Agg(this.name);
  String name;
  int recordedMs = 0;
  int estimatedMs = 0;
  final Set<String> units = {};
}


/// Title keys a deduped row can be matched by: its canonical
/// identity plus its cross-source external keys, namespaced so an
/// identity string can never collide with an external key.
/// External keys are trimmed and case-folded (a legacy spelling
/// like `MAL:777` is the same catalogue key as `mal:777`) and
/// empty keys match nothing.
List<String> _titleKeys(LedgerEntry e) => [
  if (e.identityKey != null) 'identity:${e.identityKey}',
  for (final key in e.externalKeys)
    if (key.trim().isNotEmpty) 'external:${key.trim().toLowerCase()}',
];

/// Indexes of deduped rows vetoed for Kids by proven-adult
/// evidence. Every deduped row with `isAdult == true` seeds the
/// veto with its [_titleKeys]; the veto then spreads to every row
/// sharing one of those keys — same identity on another unit or
/// day, a twin identity sharing an external key, an anonymous row
/// (no identity) carrying the same external key — and onward
/// through those rows' keys, because a chain of shared keys is
/// still one title. A null row never seeds: unknown beside false
/// on a different row does not veto the false row (the false+null
/// duplicate pair is already merged to null and gated on its own).
Set<int> _kidsVetoedRows(List<LedgerEntry> dedupedRows) {
  final rowsByKey = <String, List<int>>{};
  final keysByRow = <List<String>>[];
  for (var i = 0; i < dedupedRows.length; i++) {
    final keys = _titleKeys(dedupedRows[i]);
    keysByRow.add(keys);
    for (final key in keys) {
      rowsByKey.putIfAbsent(key, () => []).add(i);
    }
  }
  final vetoed = <int>{};
  final queue = <int>[];
  for (var i = 0; i < dedupedRows.length; i++) {
    if (dedupedRows[i].isAdult == true && vetoed.add(i)) queue.add(i);
  }
  final spreadKeys = <String>{};
  while (queue.isNotEmpty) {
    final row = queue.removeLast();
    for (final key in keysByRow[row]) {
      if (!spreadKeys.add(key)) continue;
      for (final other in rowsByKey[key] ?? const <int>[]) {
        if (vetoed.add(other)) queue.add(other);
      }
    }
  }
  return vetoed;
}

/// Adult flag for a duplicate pair (same date/kind/identity/unit),
/// stricter than [mergeLedgerAdult]: false survives only when BOTH
/// copies said false. One true copy vetoes the pair outright, and
/// one unknown (null) copy means the pair is not proven safe, so it
/// stays unknown — a false+null pair must not reach a Kids top list
/// on the strength of the false copy alone. [mergeLedgerAdult]
/// keeps its ledger-snapshot doctrine (false is proof against
/// unknown) for the recording path; this is the aggregation gate.
bool? _mergeDuplicateAdult(bool? a, bool? b) {
  if (a == true || b == true) return true;
  if (a == false && b == false) return false;
  return null;
}

/// Merges two daily rows for the same unit by taking the largest credit:
/// a re-flush of the same segment is a correction, never a second helping.
LedgerEntry _mergeDuplicate(LedgerEntry prev, LedgerEntry e) =>
    prev.copyWith(
      title: e.title.isNotEmpty ? e.title : prev.title,
      genres: e.genres.isNotEmpty ? e.genres : prev.genres,
      format: e.format != 'unknown' ? e.format : prev.format,
      recordedMs: e.recordedMs > prev.recordedMs
          ? e.recordedMs
          : prev.recordedMs,
      estimatedMs: e.estimatedMs > prev.estimatedMs
          ? e.estimatedMs
          : prev.estimatedMs,
      unknownUnits: e.unknownUnits > prev.unknownUnits
          ? e.unknownUnits
          : prev.unknownUnits,
      pagesRead: e.pagesRead > prev.pagesRead ? e.pagesRead : prev.pagesRead,
      completed: prev.completed || e.completed,
      isAdult: _mergeDuplicateAdult(prev.isAdult, e.isAdult),
      externalKeys: {...prev.externalKeys, ...e.externalKeys}.toList()..sort(),
    );
