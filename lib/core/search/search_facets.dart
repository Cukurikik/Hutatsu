import 'package:equatable/equatable.dart';

import '../models/media_detail.dart' show MediaStatus;
import '../models/media_item.dart';
import '../privacy/adult_genre.dart';

/// Faceted narrowing over search results that are ALREADY fetched.
///
/// UX7: the Filter button on Search now offers year / season / format /
/// status / minimum score / genre / source as multi-select facets. Every
/// value comes from the result rows themselves ([MediaItem.year],
/// [MediaItem.season], [MediaItem.format], [MediaItem.status],
/// [MediaItem.score], [MediaItem.genres], [MediaItem.sourceId]) — applying
/// a facet never sends a new query anywhere, to any provider. A facet
/// group with no data in the current results offers nothing (the sheet
/// hides it), exactly like the existing status/audio groups.
///
/// Selection semantics: OR inside one facet group (2023 or 2024), AND
/// across groups (2024 AND Action AND score 70+). An item missing the
/// data a selected group keys on never matches that group — that is what
/// filtering means, and the sheet discloses it where it matters.
///
/// The selection is session-only by construction: nothing here is
/// persisted, so an incognito/Kids session leaves no trace on disk and a
/// fresh Search starts unfiltered. (AY31 named presets persist only
/// through SearchFilterPresetStore, per profile, incognito-sealed.)
///
/// AY31 genre operators: [GenreOperator.or] is the historical
/// any-match; [GenreOperator.and] requires every picked genre;
/// [SearchFacets.excludedGenres] is NOT — an item carrying any
/// excluded genre never matches, whatever else it carries.
enum GenreOperator { or, and }

class SearchFacets extends Equatable {
  const SearchFacets({
    this.years = const {},
    this.seasons = const {},
    this.formats = const {},
    this.statuses = const {},
    this.genres = const {},
    this.genreMode = GenreOperator.or,
    this.excludedGenres = const {},
    this.sourceIds = const {},
    this.minScore,
  }) : assert(
         minScore == null || (minScore >= 0 && minScore <= 100),
         'minScore is on the 0..100 scale',
       );

  /// Release years, e.g. `{2023, 2024}`.
  final Set<int> years;

  /// Release seasons, stored lowercase (`winter` / `spring` /
  /// `summer` / `fall`); matched case-insensitively like genres,
  /// because provider spelling is not guaranteed lowercase.
  final Set<String> seasons;

  /// Formats, stored lowercase: `tv`, `movie`, `ova`, `ona`,
  /// `special`, `music`, `manga`, `novel`, `one_shot`, …;
  /// matched case-insensitively like genres.
  final Set<String> formats;

  /// Publication statuses.
  final Set<MediaStatus> statuses;

  /// Genre names, stored lowercase; matched case-insensitively.
  final Set<String> genres;

  /// How [genres] combine: OR (any) or AND (every one).
  final GenreOperator genreMode;

  /// NOT genres, stored lowercase: carrying any one excludes the item.
  final Set<String> excludedGenres;

  /// Source ids the results may come from.
  final Set<String> sourceIds;

  /// Minimum community score, 0–100, or null for any.
  final int? minScore;

  bool get isEmpty =>
      years.isEmpty &&
      seasons.isEmpty &&
      formats.isEmpty &&
      statuses.isEmpty &&
      genres.isEmpty &&
      excludedGenres.isEmpty &&
      sourceIds.isEmpty &&
      minScore == null;

  bool get isNotEmpty => !isEmpty;

  /// How many facet GROUPS are narrowing (badge count, same convention as
  /// the metadata sheet: three picked years are one active filter).
  int get activeGroupCount =>
      (years.isNotEmpty ? 1 : 0) +
      (seasons.isNotEmpty ? 1 : 0) +
      (formats.isNotEmpty ? 1 : 0) +
      (statuses.isNotEmpty ? 1 : 0) +
      ((genres.isNotEmpty || excludedGenres.isNotEmpty) ? 1 : 0) +
      (sourceIds.isNotEmpty ? 1 : 0) +
      (minScore != null ? 1 : 0);

  /// True when [item] passes every selected group.
  bool matches(MediaItem item) {
    if (years.isNotEmpty && (item.year == null || !years.contains(item.year))) {
      return false;
    }
    if (seasons.isNotEmpty && !_facetHit(seasons, item.season)) {
      return false;
    }
    if (formats.isNotEmpty && !_facetHit(formats, item.format)) {
      return false;
    }
    if (statuses.isNotEmpty &&
        (item.status == null || !statuses.contains(item.status))) {
      return false;
    }
    final itemGenres = {
      for (final g in item.genres) g.trim().toLowerCase(),
    }..remove('');
    if (excludedGenres.isNotEmpty &&
        itemGenres.any(excludedGenres.contains)) {
      return false;
    }
    if (genres.isNotEmpty) {
      final ok = switch (genreMode) {
        GenreOperator.or => itemGenres.any(genres.contains),
        GenreOperator.and => genres.every(itemGenres.contains),
      };
      if (!ok) return false;
    }
    if (sourceIds.isNotEmpty && !sourceIds.contains(item.sourceId)) {
      return false;
    }
    if (minScore != null && (item.score == null || item.score! < minScore!)) {
      return false;
    }
    return true;
  }

  SearchFacets copyWith({
    Set<int>? years,
    Set<String>? seasons,
    Set<String>? formats,
    Set<MediaStatus>? statuses,
    Set<String>? genres,
    GenreOperator? genreMode,
    Set<String>? excludedGenres,
    Set<String>? sourceIds,
    int? minScore,
    bool clearMinScore = false,
  }) => SearchFacets(
    years: years ?? this.years,
    seasons: seasons ?? this.seasons,
    formats: formats ?? this.formats,
    statuses: statuses ?? this.statuses,
    genres: genres ?? this.genres,
    genreMode: genreMode ?? this.genreMode,
    excludedGenres: excludedGenres ?? this.excludedGenres,
    sourceIds: sourceIds ?? this.sourceIds,
    minScore: clearMinScore ? null : (minScore ?? this.minScore),
  );

  static Set<T> _toggled<T>(Set<T> set, T value) =>
      set.contains(value) ? ({...set}..remove(value)) : {...set, value};

  SearchFacets toggleYear(int year) => copyWith(years: _toggled(years, year));
  SearchFacets toggleSeason(String season) {
    final key = _facetKey(season);
    return key == null ? this : copyWith(seasons: _toggled(seasons, key));
  }

  SearchFacets toggleFormat(String format) {
    final key = _facetKey(format);
    return key == null ? this : copyWith(formats: _toggled(formats, key));
  }
  SearchFacets toggleStatus(MediaStatus status) =>
      copyWith(statuses: _toggled(statuses, status));
  /// AY13: a genre is never both picked and excluded — picking one
  /// lifts its NOT and excluding one drops the pick, whichever
  /// surface toggles it. Before this the two toggles were
  /// independent, so a stored preset (or a second surface) could
  /// hold the conflict and [matches] then rejected everything:
  /// the NOT vetoed the very genre the pick required.
  SearchFacets toggleGenre(String genre) {
    final key = genre.trim().toLowerCase();
    final next = _toggled(genres, key);
    return copyWith(
      genres: next,
      excludedGenres: next.contains(key)
          ? ({...excludedGenres}..remove(key))
          : excludedGenres,
    );
  }

  SearchFacets toggleExcludedGenre(String genre) {
    final key = genre.trim().toLowerCase();
    final next = _toggled(excludedGenres, key);
    return copyWith(
      excludedGenres: next,
      genres: next.contains(key) ? ({...genres}..remove(key)) : genres,
    );
  }
  SearchFacets withGenreMode(GenreOperator mode) =>
      copyWith(genreMode: mode);

  /// AY31 preset serialization. AY13 fail-closed decode: a genre
  /// both picked and excluded resolves to NOT (the pick is dropped,
  /// matching the veto in [matches]); an unknown genreMode narrows
  /// to AND instead of widening to OR; years outside a sane release
  /// range and unknown seasons are dropped per entry instead of
  /// silently matching nothing forever. Statuses ride by enum name
  /// so indexes may shift.
  Map<String, Object?> toMap() => {
    'v': 1,
    'years': years.toList(),
    'seasons': seasons.toList(),
    'formats': formats.toList(),
    'statuses': [for (final s in statuses) s.name],
    'genres': genres.toList(),
    'genreMode': genreMode.name,
    'excludedGenres': excludedGenres.toList(),
    'sourceIds': sourceIds.toList(),
    'minScore': minScore,
  };

  static SearchFacets fromMap(Object? raw) {
    if (raw is! Map) return const SearchFacets();
    Set<String> strings(String key) => {
      if (raw[key] is List)
        for (final v in raw[key] as List)
          if (v is String && v.trim().isNotEmpty) v.trim().toLowerCase(),
    };
    final score = raw['minScore'];
    final excluded = strings('excludedGenres');
    final mode = raw['genreMode'];
    return SearchFacets(
      years: {
        if (raw['years'] is List)
          for (final v in raw['years'] as List)
            if (v is num && v == v.toInt() && v >= 1900 && v <= 2100)
              v.toInt(),
      },
      seasons: {
        for (final s in strings('seasons'))
          if (_seasonOrder.contains(s)) s,
      },
      formats: strings('formats'),
      statuses: {
        for (final name in strings('statuses'))
          for (final s in MediaStatus.values)
            if (s.name == name) s,
      },
      // NOT wins a stored conflict (see toggleGenre).
      genres: {
        for (final g in strings('genres'))
          if (!excluded.contains(g)) g,
      },
      // Absent mode is the legacy OR default; a present but unknown
      // mode is corruption and narrows to AND, never widens.
      genreMode: mode == null || mode == GenreOperator.or.name
          ? GenreOperator.or
          : GenreOperator.and,
      excludedGenres: excluded,
      sourceIds: {
        if (raw['sourceIds'] is List)
          for (final v in raw['sourceIds'] as List)
            if (v is String && v.trim().isNotEmpty) v.trim(),
      },
      minScore: score is num && score >= 0 && score <= 100
          ? score.toInt()
          : null,
    );
  }
  SearchFacets toggleSource(String sourceId) =>
      copyWith(sourceIds: _toggled(sourceIds, sourceId));

  @override
  List<Object?> get props => [
    years,
    seasons,
    formats,
    statuses,
    genres,
    genreMode,
    excludedGenres,
    sourceIds,
    minScore,
  ];
}

/// One offerable facet value with how many current results carry it.
class FacetOption<T> extends Equatable {
  const FacetOption(this.value, this.count);

  final T value;
  final int count;

  @override
  List<Object?> get props => [value, count];
}

/// The facet values the current result set can actually offer, each with
/// a live count. Derived from the rows on screen — never a fixed list —
/// so a chip always matches at least one result.
class AvailableFacets extends Equatable {
  const AvailableFacets({
    this.years = const [],
    this.seasons = const [],
    this.formats = const [],
    this.statuses = const [],
    this.genres = const [],
    this.sources = const [],
    this.hasScore = false,
  });

  /// Newest first.
  final List<FacetOption<int>> years;

  /// Calendar order: winter, spring, summer, fall.
  final List<FacetOption<String>> seasons;

  /// Most common first, then alphabetical.
  final List<FacetOption<String>> formats;
  final List<FacetOption<MediaStatus>> statuses;

  /// Display spelling (first seen), alphabetical, capped like
  /// [SearchState.availableGenres] so the sheet stays a sheet.
  final List<FacetOption<String>> genres;

  /// (sourceId, sourceName) pairs, most results first.
  final List<FacetOption<(String, String)>> sources;

  /// At least one result carries a community score.
  final bool hasScore;

  bool get isEmpty =>
      years.isEmpty &&
      seasons.isEmpty &&
      formats.isEmpty &&
      statuses.isEmpty &&
      genres.isEmpty &&
      sources.isEmpty &&
      !hasScore;

  @override
  List<Object?> get props => [
    years,
    seasons,
    formats,
    statuses,
    genres,
    sources,
    hasScore,
  ];
}

/// Canonical facet key: trimmed lowercase, null when blank.
/// Season/format spelling varies by provider (`TV`, `Spring`),
/// so both sides of every comparison go through here — the
/// same normalisation genres have always had.
String? _facetKey(String? raw) {
  final key = raw?.trim().toLowerCase();
  return (key == null || key.isEmpty) ? null : key;
}

bool _facetHit(Set<String> selected, String? value) {
  final key = _facetKey(value);
  return key != null && selected.any((s) => _facetKey(s) == key);
}

const List<String> _seasonOrder = ['winter', 'spring', 'summer', 'fall'];

/// Derives [AvailableFacets] from result [groups] (source id, source
/// name, rows).
///
/// Gate: [adultAllowed] defaults to the caller's fail-closed answer —
/// when false (Kids, incognito, identity not loaded yet, or the 18+
/// Privacy switch off) adult rows contribute nothing to any count and
/// adult genre names are never offered as chips. The adult facet is the
/// existing 18+ toggle, never a filter chip.
AvailableFacets deriveAvailableFacets(
  Iterable<({String sourceId, String sourceName, List<MediaItem> items})>
  groups, {
  required bool adultAllowed,
}) {
  final years = <int, int>{};
  final seasons = <String, int>{};
  final formats = <String, int>{};
  final statuses = <MediaStatus, int>{};
  final genres = <String, (String, int)>{};
  final sources = <(String, String), int>{};
  var hasScore = false;

  void bump<T>(Map<T, int> map, T key) => map[key] = (map[key] ?? 0) + 1;

  for (final group in groups) {
    for (final item in group.items) {
      if (!adultAllowed &&
          (item.isAdult || item.genres.any(isAdultGenreName))) {
        continue;
      }
      bump(sources, (group.sourceId, group.sourceName));
      if (item.year != null) bump(years, item.year!);
      final seasonKey = _facetKey(item.season);
      if (seasonKey != null && _seasonOrder.contains(seasonKey)) {
        bump(seasons, seasonKey);
      }
      final formatKey = _facetKey(item.format);
      if (formatKey != null) {
        bump(formats, formatKey);
      }
      if (item.status != null) bump(statuses, item.status!);
      if (item.score != null) hasScore = true;
      // One row counts once per genre however many spellings of
      // it the provider listed: the count is results carrying
      // the value, not mentions of it.
      final countedGenres = <String>{};
      for (final genre in item.genres) {
        final trimmed = genre.trim();
        if (trimmed.isEmpty) continue;
        if (!adultAllowed && isAdultGenreName(trimmed)) continue;
        final key = trimmed.toLowerCase();
        if (!countedGenres.add(key)) continue;
        final seen = genres[key];
        genres[key] = (seen?.$1 ?? trimmed, (seen?.$2 ?? 0) + 1);
      }
    }
  }

  List<FacetOption<T>> byCount<T>(Map<T, int> map) {
    final out = [for (final e in map.entries) FacetOption(e.key, e.value)];
    out.sort((a, b) {
      final c = b.count.compareTo(a.count);
      return c != 0 ? c : '${a.value}'.compareTo('${b.value}');
    });
    return out;
  }

  final yearOptions = [
    for (final e in years.entries) FacetOption(e.key, e.value),
  ]..sort((a, b) => b.value.compareTo(a.value));
  final genreOptions = [
    for (final e in genres.values) FacetOption(e.$1, e.$2),
  ]..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));

  return AvailableFacets(
    years: yearOptions,
    seasons: [
      for (final s in _seasonOrder)
        if (seasons[s] != null) FacetOption(s, seasons[s]!),
    ],
    formats: byCount(formats),
    statuses: byCount(statuses),
    genres: genreOptions.take(20).toList(),
    // One source is not a choice; the group only exists with 2+.
    sources: sources.length < 2 ? const [] : byCount(sources),
    hasScore: hasScore,
  );
}
