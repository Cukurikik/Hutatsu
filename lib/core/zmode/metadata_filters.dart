import 'dart:convert';

import 'zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Sentinel for [MetaFilters.copyWith]: distinguishes "argument omitted"
/// (keep the current value) from an explicit `null` (clear the field).
const Object _unset = Object();

/// Filters for a metadata-provider search or browse.
///
/// Only AniList (anime/manga) and TMDB (movies/TV) apply these. MAL and Simkl
/// accept the parameters and return unfiltered results — verified against both
/// APIs — so the UI must not offer filters while one of those is the active
/// provider rather than showing results that only look filtered.
/// AY12: how picked genres combine. [all] is the historical
/// server behaviour (AniList `genre_in`, TMDB comma `with_genres`);
/// [any] is OR (TMDB pipe; AniList has no OR clause in its proven
/// schema, so the catalogue enforces it locally on the page).
enum MetaGenreMode { all, any }

class MetaFilters {
  const MetaFilters({
    this.genres = const [],
    this.excludedGenres = const [],
    this.genreMode = MetaGenreMode.all,
    this.tags = const [],
    this.year,
    this.season,
    this.format,
    this.status,
    this.sort = MetaSort.popularity,
    this.minScore,
    this.adult = false,
  }) : assert(minScore == null || (minScore >= 0 && minScore <= 100),
            'minScore is on the 0..100 scale');

  /// Genre names as the provider spells them, e.g. `Action`. Translated to
  /// TMDB's numeric ids on the way out; AniList takes the names directly.
  final List<String> genres;

  /// AY12: genres that must NOT appear (NOT). AniList
  /// `genre_not_in`, TMDB `without_genres`; a genre is never both
  /// picked and excluded — [cycleGenre] moves it between the two.
  final List<String> excludedGenres;

  /// AY12: AND/OR over [genres]; see [MetaGenreMode].
  final MetaGenreMode genreMode;

  /// AniList tags — finer than a genre ("Time Skip" against "Action"), and
  /// AniList's alone. Nothing else exposes them, so a tag chip is only
  /// offered while AniList is the one answering.
  final List<String> tags;
  final int? year;
  final MetaSeason? season;
  final MetaFormat? format;
  final MetaStatus? status;
  final MetaSort sort;

  /// 0-100. AniList compares on `averageScore`; TMDB on `vote_average`, which
  /// is out of 10, so it is divided on the way out.
  final int? minScore;

  /// Include adult (18+) titles. Only reachable when the Privacy switch is on,
  /// and re-checked there before any request — see [PlaybackPrefs.adultMetadata].
  final bool adult;

  /// Whether anything here would actually narrow a request. A search with
  /// nothing set must take the plain path, so an untouched sheet does not turn
  /// a search into a filtered browse.
  bool get isEmpty =>
      genres.isEmpty &&
      excludedGenres.isEmpty &&
      tags.isEmpty &&
      year == null &&
      season == null &&
      format == null &&
      status == null &&
      minScore == null &&
      !adult &&
      sort == MetaSort.popularity;

  bool get isNotEmpty => !isEmpty;

  /// Whether anything here narrows the CATALOGUE, ignoring [adult].
  ///
  /// Adult is a visibility flag, not a query. TMDB serves filters from
  /// /discover, which takes no query at all, so counting "NSFW on" as a filter
  /// sent a plain text search down the discover path — where the query is
  /// dropped and the title match is done locally against popular titles, which
  /// finds almost nothing.
  bool get narrowsCatalogue =>
      genres.isNotEmpty ||
      excludedGenres.isNotEmpty ||
      tags.isNotEmpty ||
      year != null ||
      season != null ||
      format != null ||
      status != null ||
      minScore != null ||
      sort != MetaSort.popularity;

  /// Nullable fields ([year], [season], [format], [status], [minScore])
  /// take `Object?` so three states stay distinct: omitted keeps the
  /// current value, explicit `null` clears it, a value replaces it.
  /// Passing a nullable variable therefore clears on null — callers that
  /// mean "keep on null" must omit the argument instead.
  MetaFilters copyWith({
    List<String>? genres,
    List<String>? excludedGenres,
    MetaGenreMode? genreMode,
    List<String>? tags,
    Object? year = _unset,
    Object? season = _unset,
    Object? format = _unset,
    Object? status = _unset,
    MetaSort? sort,
    Object? minScore = _unset,
    bool? adult,
  }) => MetaFilters(
    genres: genres ?? this.genres,
    excludedGenres: excludedGenres ?? this.excludedGenres,
    genreMode: genreMode ?? this.genreMode,
    tags: tags ?? this.tags,
    year: identical(year, _unset) ? this.year : year as int?,
    season: identical(season, _unset) ? this.season : season as MetaSeason?,
    format: identical(format, _unset) ? this.format : format as MetaFormat?,
    status: identical(status, _unset) ? this.status : status as MetaStatus?,
    sort: sort ?? this.sort,
    minScore: identical(minScore, _unset) ? this.minScore : minScore as int?,
    adult: adult ?? this.adult,
  );

  /// Encoded for [HomeSection]-style plumbing: the search bloc already carries
  /// an opaque per-source filter string, so riding that instead of adding a
  /// parallel channel keeps one path for "filters were applied".
  String toJson() => jsonEncode({
    if (genres.isNotEmpty) 'g': genres,
    if (excludedGenres.isNotEmpty) 'x': excludedGenres,
    if (genreMode != MetaGenreMode.all) 'gm': genreMode.name,
    if (tags.isNotEmpty) 't': tags,
    if (year != null) 'y': year,
    if (season != null) 's': season!.name,
    if (format != null) 'f': format!.name,
    if (status != null) 'st': status!.name,
    if (minScore != null) 'ms': minScore,
    if (adult) 'a': true,
    'so': sort.name,
  });

  /// AY13 fail-closed decode. Before this, one malformed entry (a
  /// non-string genre, a string year) threw inside the casts and
  /// the whole filter silently became null — an unfiltered search
  /// the user never asked for — and a stored preset could hold a
  /// genre both picked and excluded, which the server reads as
  /// genre_in + genre_not_in on the same name. Now entries are
  /// dropped per entry, names are trimmed and deduped
  /// case-insensitively (first spelling kept for display), NOT
  /// wins a conflict, an unknown genreMode narrows to
  /// [MetaGenreMode.all], and out-of-range year/minScore are
  /// dropped instead of reaching the provider (or tripping the
  /// constructor assert in debug).
  static MetaFilters? fromJson(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final m = decoded.cast<String, dynamic>();
      T? pick<T extends Enum>(List<T> values, Object? name) => name is String
          ? values.where((v) => v.name == name).firstOrNull
          : null;
      List<String> names(Object? value) {
        if (value is! List) return const [];
        final seen = <String>{};
        return [
          for (final v in value)
            if (v is String && v.trim().isNotEmpty)
              if (seen.add(v.trim().toLowerCase())) v.trim(),
        ];
      }

      int? saneInt(Object? value, int min, int max) =>
          value is num && value == value.toInt() && value >= min && value <= max
              ? value.toInt()
              : null;
      final excluded = names(m['x']);
      final excludedKeys = {for (final g in excluded) g.toLowerCase()};
      return MetaFilters(
        genres: [
          for (final g in names(m['g']))
            if (!excludedKeys.contains(g.toLowerCase())) g,
        ],
        excludedGenres: excluded,
        genreMode: pick(MetaGenreMode.values, m['gm']) ?? MetaGenreMode.all,
        tags: names(m['t']),
        year: saneInt(m['y'], 1900, 2100),
        season: pick(MetaSeason.values, m['s']),
        format: pick(MetaFormat.values, m['f']),
        status: pick(MetaStatus.values, m['st']),
        minScore: saneInt(m['ms'], 0, 100),
        adult: m['a'] == true,
        sort: pick(MetaSort.values, m['so']) ?? MetaSort.popularity,
      );
    } catch (_) {
      // A malformed string means an unfiltered search, never a crash.
      return null;
    }
  }

  /// AY12: one tap cycles a genre include -> exclude (NOT) -> off,
  /// the same cycle the phone filter sheet uses, so TV and phone
  /// teach one gesture. A genre never sits in both lists.
  MetaFilters cycleGenre(String genre) {
    // AY13: compare case/space-insensitively like matchesGenres, so
    // cycling 'action' against a stored 'Action' moves the same
    // genre instead of stacking a duplicate beside it.
    final key = genre.trim().toLowerCase();
    bool same(String g) => g.trim().toLowerCase() == key;
    if (genres.any(same)) {
      return copyWith(
        genres: [for (final g in genres) if (!same(g)) g],
        excludedGenres: [
          for (final g in excludedGenres)
            if (!same(g)) g,
          genre.trim(),
        ],
      );
    }
    if (excludedGenres.any(same)) {
      return copyWith(
        excludedGenres: [for (final g in excludedGenres) if (!same(g)) g],
      );
    }
    return copyWith(genres: [...genres, genre.trim()]);
  }

  /// AY12: whether an item carrying [itemGenres] passes the genre
  /// operator: NOT first (any excluded genre vetoes), then AND/OR
  /// over the picked genres. No picked genres passes everything
  /// the NOT side allows. Case-insensitive, like the facet match.
  bool matchesGenres(Iterable<String> itemGenres) {
    final have = {for (final g in itemGenres) g.trim().toLowerCase()};
    for (final g in excludedGenres) {
      if (have.contains(g.trim().toLowerCase())) return false;
    }
    if (genres.isEmpty) return true;
    final picked = [for (final g in genres) g.trim().toLowerCase()];
    return genreMode == MetaGenreMode.any
        ? picked.any(have.contains)
        : picked.every(have.contains);
  }
}

enum MetaSeason {
  winter('Winter'),
  spring('Spring'),
  summer('Summer'),
  fall('Fall');

  const MetaSeason(this.label);

  final String label;
}

enum MetaFormat {
  tv(label: 'TV', anilist: 'TV'),
  movie(label: 'Movie', anilist: 'MOVIE'),
  ova(label: 'OVA', anilist: 'OVA'),
  special(label: 'Special', anilist: 'SPECIAL'),
  manga(label: 'Manga', anilist: 'MANGA'),
  novel(label: 'Novel', anilist: 'NOVEL'),
  oneShot(label: 'One shot', anilist: 'ONE_SHOT');

  const MetaFormat({required this.label, required this.anilist});

  final String label;

  /// AniList `MediaFormat` value.
  final String anilist;
}

enum MetaStatus {
  releasing(label: 'Airing', anilist: 'RELEASING'),
  finished(label: 'Finished', anilist: 'FINISHED'),
  notYetReleased(label: 'Upcoming', anilist: 'NOT_YET_RELEASED'),
  cancelled(label: 'Cancelled', anilist: 'CANCELLED');

  const MetaStatus({required this.label, required this.anilist});

  final String label;

  /// AniList `MediaStatus` value.
  final String anilist;
}

enum MetaSort { popularity, score, trending, newest, title }

/// The genres offered for [kind]. AniList's list is fixed and small, and the
/// TMDB ids below cover the same ground for movies and TV, so one picker
/// serves every provider that can filter.
/// AniList's adult genre. Kept out of [metaGenresFor] unless asked for: it is
/// a real genre on every anime/manga/novel query, but offering it while the
/// Privacy switch is off would show a tile that can only ever come back empty
/// (the catalogue sends `isAdult:false`, so nothing in it can match).
const String kAdultGenre = 'Hentai';

/// The genres offered for [kind], plus [kAdultGenre] when [adult] is on.
///
/// [adult] is the caller's read of `PlaybackPrefs.adultMetadata`; the
/// repository re-checks the same switch before any request, so passing true
/// here can widen what is OFFERED but never what is returned.
List<String> metaGenresFor(ZKind kind, {bool adult = false}) {
  final base = _metaGenresFor(kind);
  if (!adult || kind == ZKind.movie || kind == ZKind.tv) return base;
  // Inserted where it sorts, not appended. These lists are alphabetical, and
  // one entry stuck on the end reads as a bolted-on afterthought — you go
  // looking under H and it is at the bottom of the grid.
  final out = [...base];
  final at = out.indexWhere((g) => g.compareTo(kAdultGenre) > 0);
  out.insert(at < 0 ? out.length : at, kAdultGenre);
  return out;
}

List<String> _metaGenresFor(ZKind kind) => switch (kind) {
  ZKind.anime || ZKind.manga || ZKind.novel => const [
    'Action',
    'Adventure',
    'Comedy',
    'Drama',
    'Ecchi',
    'Fantasy',
    'Horror',
    'Mahou Shoujo',
    'Mecha',
    'Music',
    'Mystery',
    'Psychological',
    'Romance',
    'Sci-Fi',
    'Slice of Life',
    'Sports',
    'Supernatural',
    'Thriller',
  ],
  ZKind.movie || ZKind.tv => const [
    'Action',
    'Adventure',
    'Animation',
    'Comedy',
    'Crime',
    'Documentary',
    'Drama',
    'Family',
    'Fantasy',
    'History',
    'Horror',
    'Music',
    'Mystery',
    'Romance',
    'Science Fiction',
    'Thriller',
    'War',
    'Western',
  ],
};

/// TMDB genre ids, which `/discover` takes instead of names. Movie and TV
/// share most ids; the ones that differ are handled by [tmdbGenreId].
const Map<String, int> _tmdbMovieGenres = {
  'Action': 28,
  'Adventure': 12,
  'Animation': 16,
  'Comedy': 35,
  'Crime': 80,
  'Documentary': 99,
  'Drama': 18,
  'Family': 10751,
  'Fantasy': 14,
  'History': 36,
  'Horror': 27,
  'Music': 10402,
  'Mystery': 9648,
  'Romance': 10749,
  'Science Fiction': 878,
  'Thriller': 53,
  'War': 10752,
  'Western': 37,
};

/// TV uses its own ids for the genres that exist at all on the TV side.
const Map<String, int> _tmdbTvGenres = {
  'Action': 10759,
  'Adventure': 10759,
  'Animation': 16,
  'Comedy': 35,
  'Crime': 80,
  'Documentary': 99,
  'Drama': 18,
  'Family': 10751,
  'Fantasy': 10765,
  'History': 36,
  'Mystery': 9648,
  'Science Fiction': 10765,
  'War': 10768,
  'Western': 37,
};

/// The genre names behind TMDB's `genre_ids`, which is all a list response
/// carries — full `genres` objects only come back on a detail fetch.
///
/// Without this every movie/TV item reached the app with no genres at all, so
/// anything keyed on them (the genre tiles' artwork) had nothing to match and
/// silently fell back. Ids that map to more than one name (TV folds Adventure
/// into Action, and Science Fiction into Fantasy) yield each of them; ids with
/// no entry are dropped rather than guessed.
List<String> tmdbGenreNames(List<dynamic> ids, {required bool isTv}) {
  final table = isTv ? _tmdbTvGenres : _tmdbMovieGenres;
  final out = <String>[];
  for (final raw in ids) {
    final id = raw is int ? raw : int.tryParse('$raw');
    if (id == null) continue;
    for (final e in table.entries) {
      if (e.value == id && !out.contains(e.key)) out.add(e.key);
    }
  }
  return out;
}

/// The TMDB id for [genre], or null when that genre has no equivalent on this
/// side (Horror and Thriller are movie-only, for instance) — a null must drop
/// the genre rather than send a wrong id.
TmdbGenreId? tmdbGenreId(String genre, {required bool isTv}) =>
    TmdbGenreId.fromNullable((isTv ? _tmdbTvGenres : _tmdbMovieGenres)[genre]);
