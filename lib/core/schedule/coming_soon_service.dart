import 'package:dio/dio.dart';

import '../metadata/tmdb.dart';
import '../error/network_failure.dart';
import 'schedule_models.dart';
import '../zmode/simkl_catalogue.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../time/calendar_day.dart';
import '../time/clock.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';
import 'package:hutatsu/core/collections/dedupe.dart';

/// Maps a TMDB results array to entries; drops title-less or poster-and-date-less rows.
List<ComingSoonEntry> parseTmdbResults(List<Object?> results,
    {required bool isTv}) {
  final out = <ComingSoonEntry>[];
  for (final raw in results) {
    if (raw is! Map) continue;
    final id = raw['id'];
    if (id is! int) continue;
    // Adult-flagged rows never enter the schedule (or its ICS export).
    if (raw['adult'] == true) continue;
    final title = (isTv ? raw['name'] : raw['title']) as String? ?? '';
    if (title.isEmpty) continue;
    final posterPath = raw['poster_path'] as String?;
    final dateStr = (isTv ? raw['first_air_date'] : raw['release_date']) as String?;
    final date = (dateStr != null && dateStr.isNotEmpty)
        ? DateTime.tryParse(dateStr)
        : null;
    final poster = (posterPath != null && posterPath.isNotEmpty)
        ? '${Tmdb.img}/w342$posterPath'
        : null;
    if (poster == null && date == null) continue;
    final backdropPath = raw['backdrop_path'] as String?;
    final backdrop = (backdropPath != null && backdropPath.isNotEmpty)
        ? '${Tmdb.img}/w780$backdropPath'
        : null;
    final overview = raw['overview'] as String?;
    out.add(ComingSoonEntry(
      tmdbId: TmdbId(id),
      isTv: isTv,
      title: title,
      posterUrl: ImageUrl.fromNullable(poster),
      releaseDate: date,
      backdropUrl: ImageUrl.fromNullable(backdrop),
      synopsis: (overview != null && overview.trim().isNotEmpty)
          ? overview.trim()
          : null,
    ));
  }
  return out;
}

/// Simkl publishes its whole release calendar as two static JSON files on a
/// CDN — no key, no paging, one request each. That matters because TMDB
/// Discover cannot express "a TV calendar" at all: its only forward date
/// filter for series is `first_air_date`, which is the PREMIERE, so an
/// ongoing show's next episode can never appear. See [ComingSoonService].
///
/// Rows without a TMDB id are dropped. Detail is keyed by tmdbId
/// (`zm://movie/tmdb:<n>`), so a row without one would render as a tappable
/// calendar entry that opens nothing.
List<ComingSoonEntry> parseSimklCalendar(List<Object?> rows,
    {required bool isTv}) {
  final out = <ComingSoonEntry>[];
  for (final raw in rows) {
    if (raw is! Map) continue;
    final ids = raw['ids'];
    final tmdbRaw = ids is Map ? ids['tmdb'] : null;
    final tmdbId = tmdbRaw is int ? tmdbRaw : int.tryParse('${tmdbRaw ?? ''}');
    if (tmdbId == null) continue;
    // The calendar carries every id too, and it's a few hundred rows of
    // things about to air — exactly what people open. Costs nothing to keep,
    // saves a lookup when one of them is tapped.
    SimklCatalogue.rememberSimklId(
      TmdbId(tmdbId),
      ids is Map ? (ids['simkl_id'] ?? ids['simkl']) : null,
    );

    final title = (raw['title'] as String? ?? '').trim();
    if (title.isEmpty) continue;

    // Dates carry an offset ("...T00:00:00-04:00", "-05:00" after US
    // DST ends) but name a calendar day, not an instant: converting
    // that midnight moved the release to the previous day west of the
    // feed's zone. Keep the written date; see parseReleaseCalendarDate.
    final date = parseReleaseCalendarDate('${raw['date'] ?? ''}');
    if (date == null) continue;

    String? epLabel;
    final ep = raw['episode'];
    if (isTv && ep is Map) {
      final sn = ep['season'], en = ep['episode'];
      if (sn != null && en != null) epLabel = 'S${sn}E$en';
    }

    final poster = (raw['poster'] as String?)?.trim();
    out.add(ComingSoonEntry(
      tmdbId: TmdbId(tmdbId),
      isTv: isTv,
      title: title,
      posterUrl: ImageUrl.fromNullable((poster == null || poster.isEmpty)
          ? null
          : 'https://simkl.in/posters/${poster}_m.jpg'),
      releaseDate: date,
      episodeLabel: epLabel,
      rank: raw['rank'] is int && raw['rank'] != 0 ? raw['rank'] as int : null,
    ));
  }
  // The feed repeats a title across days, and occasionally repeats the
  // same day+episode outright; key on tmdb+kind+date+episode so a real
  // weekly airing survives while a duplicate does not. isTv belongs in
  // the key: a movie and a series can share tmdb:<n> and a date.
  return dedupeBy(
    out,
    (e) => (e.tmdbId, e.isTv, e.releaseDate, e.episodeLabel),
  );
}

/// Concatenate + sort ascending by releaseDate; null dates sort last.
List<ComingSoonEntry> mergeSortByDate(
    List<ComingSoonEntry> a, List<ComingSoonEntry> b) {
  return stableSorted([...a, ...b], (x, y) {
    if (x.releaseDate != null && y.releaseDate != null) {
      final d = x.releaseDate!.compareTo(y.releaseDate!);
      if (d != 0) return d;
    } else if (x.releaseDate == null && y.releaseDate != null) {
      return 1; // undated sinks, as before
    } else if (y.releaseDate == null && x.releaseDate != null) {
      return -1;
    }
    final t = x.title.toLowerCase().compareTo(y.title.toLowerCase());
    if (t != 0) return t;
    final id = x.tmdbId.compareTo(y.tmdbId);
    return id != 0 ? id : (x.isTv ? 1 : 0).compareTo(y.isTv ? 1 : 0);
  });
}

/// Keep only genuinely-upcoming titles (release today or later) plus
/// to-be-announced (null date). TMDB's `/tv/on_the_air` reports shows that
/// are *currently* airing new episodes, but their date is the series premiere
/// — decades old for long-runners like The Daily Show. Without this filter
/// those float to the top of a "Coming Soon" list sorted ascending.
List<ComingSoonEntry> onlyUpcoming(List<ComingSoonEntry> all, DateTime now) {
  final cutoff = localDayOf(now);
  return all
      .where((e) =>
          e.releaseDate == null ||
          !localDayOf(e.releaseDate!).isBefore(cutoff))
      .toList();
}

/// Groups coming-soon entries by their local release day (dated only — TBA
/// entries with a null date are dropped since they can't sit on the calendar).
/// Each day's list is sorted by title. Used by the Schedule month/week grid.
Map<DateTime, List<ComingSoonEntry>> groupSoonByLocalDay(
    List<ComingSoonEntry> entries) {
  final map = <DateTime, List<ComingSoonEntry>>{};
  for (final e in entries) {
    final d = e.releaseDate;
    if (d == null) continue;
    final day = localDayOf(d);
    (map[day] ??= []).add(e);
  }
  for (final entry in map.entries) {
    // Most-popular first, unranked last, alphabetical within a tie. A day of
    // this calendar is ~330 rows and alphabetical buried anything worth
    // seeing under daily serials; rank is the feed's own popularity order.
    // Movies mostly have no rank (the feed only ranks ~7% of them), so that
    // side stays effectively alphabetical — no worse than before.
    map[entry.key] = stableSorted(entry.value, (a, b) {
      final ra = a.rank, rb = b.rank;
      if (ra != rb) {
        if (ra == null) return 1;
        if (rb == null) return -1;
        return ra.compareTo(rb);
      }
      final t = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      if (t != 0) return t;
      final id = a.tmdbId.compareTo(b.tmdbId);
      return id != 0 ? id : (a.isTv ? 1 : 0).compareTo(b.isTv ? 1 : 0);
    });
  }
  return map;
}

/// Fetches genuinely-upcoming movies + TV from TMDB Discover (key added by the
/// Dio interceptor for Tmdb.host). Returns `[]` on any error.
class ComingSoonService {
  ComingSoonService(this._dio, {Clock? clock})
      : _clock = clock ?? const SystemClock();
  final Dio _dio;
  final Clock _clock;

  /// Simkl's calendar, or TMDB Discover if that comes back with nothing.
  ///
  /// Cached in memory for [_cacheTtl]: the two files are ~2.8MB together, and
  /// re-opening Schedule should not re-download them. Deliberately NOT on
  /// disk — a stale calendar is worse than a slow one, and the day-level data
  /// it holds turns over constantly.
  /// Whether the LAST attempt failed because nothing could reach the network.
  ///
  /// This service returns `[]` for every failure so a bad response never
  /// breaks the screen — which also means the caller cannot tell "offline"
  /// from "genuinely nothing scheduled". Reset at the start of each attempt
  /// and read straight after, so the two can be told apart without changing
  /// the return type everything already depends on.
  bool lastFailureOffline = false;

  Future<List<ComingSoonEntry>> upcoming() async {
    lastFailureOffline = false;
    final cached = _cache;
    if (cached != null && _clock.now().difference(_cachedAt!) < _cacheTtl) {
      return cached;
    }
    final simkl = await _fromSimkl();
    if (simkl.isNotEmpty) {
      _cache = simkl;
      _cachedAt = _clock.now();
      return simkl;
    }
    // Simkl unreachable — TMDB still gives premieres and movie releases, which
    // is far less than a calendar but better than an empty screen.
    return _fromTmdb();
  }

  static const Duration _cacheTtl = Duration(hours: 6);
  List<ComingSoonEntry>? _cache;
  DateTime? _cachedAt;

  static const String _simklTv = 'https://data.simkl.in/calendar/tv.json';
  static const String _simklMovies =
      'https://data.simkl.in/calendar/movie_release.json';

  Future<List<ComingSoonEntry>> _fromSimkl() async {
    try {
      final res = await Future.wait([
        _dio.get<Object?>(_simklTv),
        _dio.get<Object?>(_simklMovies),
      ]);
      final tv = res[0].data, movies = res[1].data;
      final merged = mergeSortByDate(
        parseSimklCalendar(tv is List ? tv : const [], isTv: true),
        parseSimklCalendar(movies is List ? movies : const [], isTv: false),
      );
      return onlyUpcoming(merged, _clock.now());
    } catch (e) {
      lastFailureOffline = await isOfflineErrorConfirmed(e);
      return const [];
    }
  }

  Future<List<ComingSoonEntry>> _fromTmdb() async {
    final today = _clock.now();
    final from = _tmdbDate(today);
    // ~6 weeks out: covers the week strip and the month grid while staying a
    // bounded, fast window. We use Discover with an explicit forward date range
    // instead of /movie/upcoming + /tv/on_the_air — those are rolling lists that
    // are mostly already-released titles (their dates land in the recent past),
    // so onlyUpcoming dropped nearly all of them and the movies side came back
    // empty. Discover returns titles that actually release in the window;
    // popularity.desc leads with the notable ones, not obscure same-day filler.
    final to = _tmdbDate(addCalendarDays(today, 42));
    try {
      final movieRes = await _dio.get<Object?>(
        '${Tmdb.base}/discover/movie',
        queryParameters: {
          'primary_release_date.gte': from,
          'primary_release_date.lte': to,
          'sort_by': 'popularity.desc',
          'with_release_type': '2|3', // theatrical + digital; skips festival/TV-movie noise
        },
      );
      final tvRes = await _dio.get<Object?>(
        '${Tmdb.base}/discover/tv',
        queryParameters: {
          'first_air_date.gte': from,
          'first_air_date.lte': to,
          'sort_by': 'popularity.desc',
        },
      );
      final merged = mergeSortByDate(
        parseTmdbResults(_results(movieRes.data), isTv: false),
        parseTmdbResults(_results(tvRes.data), isTv: true),
      );
      return onlyUpcoming(merged, today); // safety net; Discover is already future-only
    } catch (e) {
      lastFailureOffline = await isOfflineErrorConfirmed(e);
      return const [];
    }
  }

  /// TMDB date filters want `YYYY-MM-DD`.
  static String _tmdbDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  List<Object?> _results(Object? data) => (data is Map<Object?, Object?> &&
          data['results'] is List<Object?>)
      ? data['results'] as List<Object?>
      : const [];
}
