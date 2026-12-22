import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';

import 'media_detail.dart';
import 'provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

part 'media_item.g.dart';

/// Tracker ids arrive as JSON numbers; a payload spelling one as a double
/// (`123.0`, e.g. from a JS provider) must read exactly like the pre-extension
/// -type `(num?)?.toInt()` cast did instead of throwing on `as MalId?`.
MalId? _malIdFromJson(num? value) =>
    value == null ? null : MalId(value.toInt());
AnilistId? _anilistIdFromJson(num? value) =>
    value == null ? null : AnilistId(value.toInt());
TmdbId? _tmdbIdFromJson(num? value) =>
    value == null ? null : TmdbId(value.toInt());

/// The window a release year may live in. Anything outside it is
/// corrupt metadata (a 0, a timestamp, a typo), never a year a rule
/// may judge by.
const int minReleaseYear = 1900;
const int maxReleaseYear = 2100;

/// [year] when it is a plausible release year, else null.
int? validReleaseYear(int? year) =>
    (year != null && year >= minReleaseYear && year <= maxReleaseYear)
        ? year
        : null;

/// Persisted [MediaItem.releaseYear], read tolerantly: an integral
/// number (`2020`, `2020.0` from a JS-shaped payload) or a plain
/// four-digit year string (`"2020"`) in range survives; anything
/// else — a bool, a list, `2020.5`, `"20x0"`, a date string, an
/// out-of-range year — reads as null instead of crashing the row.
/// Old rows simply have no key and read as null too.
int? _releaseYearFromJson(Object? value) {
  if (value is int) return validReleaseYear(value);
  if (value is double) {
    return (value.isFinite && value == value.truncateToDouble())
        ? validReleaseYear(value.toInt())
        : null;
  }
  if (value is String) {
    final v = value.trim();
    return RegExp(r'^\d{4}$').hasMatch(v)
        ? validReleaseYear(int.parse(v))
        : null;
  }
  return null;
}

/// One explicit metadata value as a release year: a year number or
/// string, an ISO date/date-time string (`2020-04-01`), a [DateTime],
/// or a partial-date map (`{'year': 2020}`, AniList's `startDate`).
/// Anything else is null. A title is never consulted — a year
/// spelled in a name is decoration, not metadata.
bool _isLeapYear(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;

int _daysInMonth(int y, int m) => switch (m) {
  2 => _isLeapYear(y) ? 29 : 28,
  4 || 6 || 9 || 11 => 30,
  _ => 31,
};

/// A calendar date that actually exists: month 1..12 and a day
/// that month of that year really has (no Feb 31, no Apr 31,
/// Feb 29 only in leap years).
bool _isRealDate(int y, int m, int d) =>
    m >= 1 && m <= 12 && d >= 1 && d <= _daysInMonth(y, m);

int? _releaseYearFromMetadata(Object? value) {
  final strict = _releaseYearFromJson(value);
  if (strict != null) return strict;
  if (value is DateTime) return validReleaseYear(value.year);
  if (value is Map) {
    // Partial-date map (AniList startDate): a stated month/day
    // must be a real calendar date, not just a plausible year
    // riding on an impossible day.
    final year = _releaseYearFromJson(value['year']);
    if (year == null) return null;
    final month = value['month'];
    final day = value['day'];
    if (month != null) {
      if (month is! int || month < 1 || month > 12) return null;
      if (day != null && (day is! int || !_isRealDate(year, month, day))) {
        return null;
      }
    } else if (day != null) {
      return null;
    }
    return year;
  }
  if (value is String) {
    // Strict ISO shape only: YYYY-MM[-DD] with two-digit month
    // and day, optionally followed by a well-formed time. A
    // single-digit month, trailing junk, or an impossible
    // calendar date states no year at all.
    final m = RegExp(
      r'^(\d{4})-(\d{2})(?:-(\d{2}))?'
      r'(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?'
      r'(?:Z|([+-])(\d{2}):?(\d{2}))?)?$',
    ).firstMatch(value.trim());
    if (m == null) return null;
    final year = int.parse(m.group(1)!);
    final month = int.parse(m.group(2)!);
    final day = m.group(3) == null ? 1 : int.parse(m.group(3)!);
    if (!_isRealDate(year, month, day)) return null;
    if (m.group(4) != null) {
      // A time needs a stated day: `2021-01T10:00` is not a
      // date-time, it is a month wearing a clock.
      if (m.group(3) == null) return null;
      final hh = int.parse(m.group(4)!);
      final mm = int.parse(m.group(5)!);
      final ss = m.group(6) == null ? 0 : int.parse(m.group(6)!);
      if (hh > 23 || mm > 59 || ss > 59) return null;
      if (m.group(7) != null) {
        // A real UTC offset: at most 14:00, minutes under 60.
        // `+24:00` / `+09:60` / `+14:30` state no real instant.
        final oh = int.parse(m.group(8)!);
        final om = int.parse(m.group(9)!);
        if (oh > 14 || om > 59 || (oh == 14 && om != 0)) return null;
      }
    }
    return validReleaseYear(year);
  }
  return null;
}

/// The release year explicit catalogue/detail metadata states, in
/// precedence order: a [year] field (`seasonYear`, Simkl `year`,
/// [MediaDetail.year]), a release/first-air [date], then a
/// [startDate] (date string, [DateTime], or partial-date map). The
/// first value that actually states a valid year wins; an invalid
/// earlier value does not block a valid later one.
int? parseReleaseYear({Object? year, Object? date, Object? startDate}) {
  for (final value in [year, date, startDate]) {
    final parsed = _releaseYearFromMetadata(value);
    if (parsed != null) return parsed;
  }
  return null;
}

/// Basis spelling of the believable-year bounds, kept as aliases so
/// callers written against either name read the same window.
const int kMinReleaseYear = minReleaseYear;
const int kMaxReleaseYear = maxReleaseYear;

/// One already-stated value as a release year, basis semantics: an
/// int, a whole double, a digit string, or a real ISO calendar date
/// (`2020-04-01`). A partial-date map, a [DateTime], a year-month
/// string, or anything fractional/absurd is null — those shapes are
/// catalogue metadata for [parseReleaseYear]'s named fields, not a
/// stored/sync value, and a corrupt row must read unknown, never a
/// clamped or invented year.
int? parseReleaseYearValue(Object? value) {
  final int? year = switch (value) {
    int v => v,
    double v when v.isFinite && v == v.roundToDouble() => v.toInt(),
    String v => _yearFromDateString(v),
    _ => null,
  };
  return validReleaseYear(year);
}

int? _yearFromDateString(String raw) {
  final v = raw.trim();
  final m = RegExp(r'^(\d{4})(?:-(\d{2})-(\d{2}))?$').firstMatch(v);
  if (m == null) return null;
  final year = int.parse(m.group(1)!);
  if (m.group(2) == null) return year;
  final month = int.parse(m.group(2)!);
  final day = int.parse(m.group(3)!);
  return _isRealDate(year, month, day) ? year : null;
}

/// One row in a search / browse listing. The video-native analogue of
/// Sozo Read's `BookItem`.
@JsonSerializable()
final class MediaItem extends Equatable {
  final EntityId id;
  final String title;

  /// Optional romanized / English alternative title. Null when the source
  /// doesn't provide one; UI falls back to [title].
  final String? englishTitle;
  final ImageUrl? cover;
  final Map<String, String>? coverHeaders;

  /// Wide 16:9 art (AniList `bannerImage` / TMDB `backdrop_path`), for the
  /// home hero. Null outside Z Mode — every existing source keeps rendering
  /// its hero from [cover], exactly as before this field existed.
  final ImageUrl? banner;

  /// Addon title artwork; kept out of saved list and cloud payloads.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final ImageUrl? titleLogo;

  /// Catalogue artwork shape; a browse hint, not saved library data.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? posterShape;

  @JsonKey(includeFromJson: false, includeToJson: false)
  final ImageUrl? landscapePoster;
  final WebUrl url;
  final ProviderType type;
  final SourceId sourceId;

  /// Release quality the source claims for this title — "4K", "HD", "CAM"…
  /// Shown as a poster badge. CloudStream is the only ecosystem that reports
  /// one, and plenty of its providers leave it unset, so null is the norm.
  ///
  /// Deliberately not serialized: it's a browse-time hint, not something My
  /// List needs to remember, and keeping it out means the stored shape (and
  /// the generated (de)serializer) is untouched.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? quality;

  /// "SUB", "DUB" or "SUB DUB" — what an anime listing offers, for the poster
  /// badge. CloudStream anime sources only; null everywhere else, which is the
  /// normal case rather than a failure.
  final String? dubBadge;

  final int? subCount;
  final int? dubCount;

  /// MyAnimeList id, when the source exposes it (anime). Carried so tracker
  /// sync (AniList) can match this title without re-fetching the detail.
  @JsonKey(fromJson: _malIdFromJson)
  final MalId? malId;

  /// AniList's own media id. Plenty of AniList entries carry no MAL id at all
  /// — Korean and Chinese titles especially — and without this they had no
  /// metadata identity, so a tap fell back to searching for their name.
  @JsonKey(fromJson: _anilistIdFromJson)
  final AnilistId? anilistId;

  /// TMDB id (movies/series) for Simkl tracking; [tmdbIsTv] selects namespace.
  @JsonKey(fromJson: _tmdbIdFromJson)
  final TmdbId? tmdbId;
  final bool tmdbIsTv;

  /// IMDb id (e.g. `tt1234567`) for Simkl tracking when no TMDB id is exposed.
  final ImdbId? imdbId;

  /// Which metadata catalogue this title came from, stamped when it is saved.
  ///
  /// A saved title keeps the provider that gave it to you: change your
  /// Settings pick later and your list still opens each entry where it came
  /// from. It cannot be inferred afterwards — AniList and MAL both key on
  /// `mal:`, TMDB and Simkl both on `tmdb:` — so it is recorded at save time.
  /// Null on anything saved before this existed, and on source titles, which
  /// carry their real source in [sourceId] already.
  final String? savedFrom;

  /// When this was saved, in millis since epoch. Stamped alongside
  /// [savedFrom].
  ///
  /// "Recently added" used to trust the order the Hive box iterated in, which
  /// is not a record of anything: a cloud restore repopulates the box in
  /// whatever order the rows come back, and deletions perturb what is left.
  /// Null on entries saved before this existed — those keep store order,
  /// after everything that does have a date.
  final int? savedAtMs;

  /// Release year, when the catalogue/detail that produced this row
  /// explicitly stated one (AniList `seasonYear`/`startDate`, MAL
  /// `start_season`/`start_date`, Simkl `year`, TMDB release/first-air
  /// date). Persisted with the saved row so smart-collection year
  /// rules can judge it; null on rows saved before this existed and
  /// on sources that state no year — unknown, never invented from
  /// the title. See [parseReleaseYear].
  @JsonKey(fromJson: _releaseYearFromJson)
  final int? releaseYear;

  /// Genres, when the source provides them on the search/browse item itself
  /// (Mihon/Aniyomi carry these; most sources don't and this stays empty).
  /// Drives the search screen's genre filter — see [MediaDetail.genres] for
  /// the on-demand detail equivalent.
  final List<String> genres;

  /// AY11: catalogue tags (AniList ranked tags) when the payload
  /// already carried them, serialized like [genres] so a saved row
  /// keeps the signal the Because-You scorer ranks on. Empty on
  /// source rows and payloads that never stated tags — never
  /// invented, never fetched extra for this.
  final List<String> tags;

  /// AY11: creators (main studios / authors) under the same rule
  /// as [tags]: carried only when the catalogue payload already
  /// stated them, serialized with the saved row.
  final List<String> creators;

  /// Publication status, when the source provides it on the search/browse item
  /// itself (Mihon/Aniyomi carry it — same `status` field already parsed for
  /// [MediaDetail.status], now also carried on the list item). Null — NOT
  /// [MediaStatus.unknown] — means "this source didn't say", so an explicitly
  /// reported "unknown" status and "no data at all" stay distinguishable;
  /// see [mediaItemFromSManga]/[mediaItemFromSAnime] for the mapping. Drives
  /// the search screen's Status filter, which self-hides when nothing in the
  /// current results carries one.
  final MediaStatus? status;

  /// Community score, 0-100, from the metadata catalogue.
  ///
  /// All four providers report one and each catalogue already normalises it
  /// for [MediaDetail.score] — AniList is natively 0-100, MAL/TMDB/Simkl are
  /// x10 — so this is that same number carried on the list item, letting a
  /// poster show it without opening the title.
  ///
  /// Null on source rows: an extension knows what it can stream, not what the
  /// internet makes of it. That is what keeps the badge off source posters
  /// without any caller having to ask which kind of row it is holding.
  final int? score;


  /// True only when a catalogue explicitly marks this listing adult.
  final bool isAdult;

  /// Release year the catalogue reports for this listing, when it reports
  /// one on the list row itself (MAL `start_season.year`, TMDB/Simkl
  /// release dates). Null on source rows and older payloads. Drives the
  /// faceted search filter (UX7) and the Newest sort.
  ///
  /// Deliberately not serialized, like [quality]: a browse-time hint, not
  /// something My List needs to remember, so the stored shape (and the
  /// generated (de)serializer) is untouched.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final int? year;

  /// Release season, lowercase (`winter`/`spring`/`summer`/`fall`), when
  /// the catalogue reports one on the list row (MAL `start_season`).
  /// Never derived from a release month — a film opening in April is not
  /// a "spring season" title. Not serialized, like [year].
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? season;

  /// Format, lowercase provider spelling (`tv`, `movie`, `ova`, `ona`,
  /// `special`, `music`, `manga`, `novel`, `one_shot`, …), when the
  /// catalogue reports one on the list row. Not serialized, like [year].
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? format;

  const MediaItem({
    required this.id,
    required this.title,
    this.englishTitle,
    this.cover,
    this.coverHeaders,
    this.banner,
    this.titleLogo,
    this.posterShape,
    this.landscapePoster,
    required this.url,
    required this.type,
    required this.sourceId,
    this.quality,
    this.dubBadge,
    this.subCount,
    this.dubCount,
    this.savedFrom,
    this.savedAtMs,
    this.malId,
    this.anilistId,
    this.tmdbId,
    this.tmdbIsTv = false,
    this.imdbId,
    this.genres = const [],
    this.tags = const [],
    this.creators = const [],
    this.status,
    this.score,
    this.releaseYear,
    this.isAdult = false,
    this.year,
    this.season,
    this.format,
  }) : assert(score == null || (score >= 0 && score <= 100),
            'score is on the 0..100 scale'),
        assert(
            releaseYear == null ||
                (releaseYear >= minReleaseYear &&
                    releaseYear <= maxReleaseYear),
            'releaseYear is a year in $minReleaseYear..$maxReleaseYear'),
        assert(subCount == null || subCount >= 0, 'subCount is a count'),
        assert(dubCount == null || dubCount >= 0, 'dubCount is a count'),
        assert(savedAtMs == null || savedAtMs >= 0,
            'savedAtMs is ms since epoch'),
        assert(year == null || (year >= 1900 && year <= 2100),
            'year is a release year');

  factory MediaItem.fromJson(Map<String, dynamic> json) =>
      _$MediaItemFromJson(json);
  Map<String, dynamic> toJson() => _$MediaItemToJson(this);

  MediaItem copyWith({
    String? title,
    ImageUrl? titleLogo,
    String? posterShape,
    ImageUrl? landscapePoster,
    SourceId? sourceId,
    int? subCount,
    int? dubCount,
    MalId? malId,
    AnilistId? anilistId,
    TmdbId? tmdbId,
    ImdbId? imdbId,
    String? savedFrom,
    int? savedAtMs,
    int? releaseYear,
    bool? isAdult,
    bool? tmdbIsTv,
    List<String>? tags,
    List<String>? creators,
  }) => MediaItem(
    id: id,
    title: title ?? this.title,
    englishTitle: englishTitle,
    cover: cover,
    coverHeaders: coverHeaders,
    banner: banner,
    titleLogo: titleLogo ?? this.titleLogo,
    posterShape: posterShape ?? this.posterShape,
    landscapePoster: landscapePoster ?? this.landscapePoster,
    url: url,
    type: type,
    sourceId: sourceId ?? this.sourceId,
    quality: quality,
    dubBadge: dubBadge,
    subCount: subCount ?? this.subCount,
    dubCount: dubCount ?? this.dubCount,
    malId: malId ?? this.malId,
    anilistId: anilistId ?? this.anilistId,
    tmdbId: tmdbId ?? this.tmdbId,
    tmdbIsTv: tmdbIsTv ?? this.tmdbIsTv,
    imdbId: imdbId ?? this.imdbId,
    savedFrom: savedFrom ?? this.savedFrom,
    savedAtMs: savedAtMs ?? this.savedAtMs,
    // Carried, not re-derived. These three were being dropped: copyWith lists
    // fields by hand, so anything added to the constructor and forgotten here
    // is silently lost by every caller — and copyWith is how a row gets
    // re-pointed at another source.
    genres: genres,
    tags: tags ?? this.tags,
    creators: creators ?? this.creators,
    status: status,
    score: score,
    releaseYear: releaseYear ?? this.releaseYear,
    isAdult: isAdult ?? this.isAdult,
    // Browse hints carried for the same reason as the three above: a
    // re-pointed row must not lose its facet data.
    year: year,
    season: season,
    format: format,
  );

  /// This row enriched from [detail]: its explicit release year
  /// ([MediaDetail.year], else its start date) when the row itself
  /// carries none, and its adult mark OR-ed in — the detail page
  /// is where a title saved from a year-less / unmarked list row
  /// (MAL/Simkl rows state no adult flag) learns both. A row that
  /// already states a valid year keeps it. Adult evidence only
  /// ever rises: a detail saying adult raises the row, a detail
  /// saying nothing (false) never lowers adult evidence the row
  /// already carries. A detail that states neither changes
  /// nothing (returns this).
  MediaItem withDetailReleaseYear(MediaDetail detail) {
    final year =
        validReleaseYear(releaseYear) ??
        parseReleaseYear(year: detail.year, startDate: detail.startDate);
    final adult = isAdult || detail.isAdult;
    // AY11: a row saved from a list payload that stated no
    // tags/creators learns them from its detail page (non-spoiler
    // tags only, capped), so the saved seed can rank on them.
    // A row that already states its own keeps them.
    final learnedTags = tags.isEmpty
        ? [
            for (final t in detail.tags)
              if (!t.isSpoiler && t.name.trim().isNotEmpty) t.name.trim(),
          ].take(12).toList()
        : tags;
    final learnedCreators = creators.isEmpty
        ? [
            for (final s in detail.studios)
              if (s.trim().isNotEmpty) s.trim(),
          ].take(4).toList()
        : creators;
    if (year == releaseYear &&
        adult == isAdult &&
        learnedTags.length == tags.length &&
        learnedCreators.length == creators.length) {
      return this;
    }
    return copyWith(
      releaseYear: year,
      isAdult: adult,
      tags: learnedTags,
      creators: learnedCreators,
    );
  }

  /// The one official dedupe identity of a [MediaItem] (round 63).
  ///
  /// A record `(sourceId, catalogueKind, taggedIdentity)`, never a
  /// joined string — a separator inside an id/sourceId (`a|b` + `c`
  /// vs `a` + `b|c`) must not be able to forge a collision.
  ///
  ///  * `taggedIdentity` is `'id:<id>'` when [id] is non-empty, else
  ///    `'url:<url>'`. The tag matters: `id: 'https://x'` and
  ///    `id: ''` + `url: 'https://x'` are different rows. When both
  ///    are empty the item has no identity and this is null — dedupe
  ///    helpers keep null-keyed rows, never collapse them into one.
  ///  * `catalogueKind` is only set for the `zm` metadata
  ///    pseudo-source (see `ZmodeIds`), whose id space overlaps
  ///    across kinds: TMDB movie and TV share `tmdb:<n>` (and both
  ///    carry [ProviderType.movie], so [type] cannot separate them),
  ///    MAL anime and manga share `mal:<n>`. The kind is read from
  ///    the `zm://<kind>/...` url, falling back to [type] when the
  ///    url does not spell one. For real sources it is empty: an id
  ///    is unique within its source, and [type] can be reclassified
  ///    between pages, which would let a duplicate through.
  ///  * No normalisation: no trim, no case folding, no trailing
  ///    slash or tracking-query stripping. Title/cover/score are
  ///    not identity. A changed url under the same source+id is the
  ///    same title; the same url under a different id is a
  ///    different edition and stays a separate card.
  (String, String, String)? get identityKey {
    if (id.isEmpty && url.isEmpty) return null;
    var catalogueKind = '';
    if (sourceId == 'zm') {
      // Literal prefix parse instead of importing ZmodeIds, which
      // would invert the model -> zmode layering. Keep in step with
      // ZmodeIds.showUrl (`zm://<kind>/<id>`).
      const prefix = 'zm://';
      catalogueKind = type.name;
      if (url.startsWith(prefix)) {
        final rest = url.substring(prefix.length);
        final slash = rest.indexOf('/');
        if (slash > 0) catalogueKind = rest.substring(0, slash);
      }
    }
    return (
      sourceId,
      catalogueKind,
      id.isNotEmpty ? 'id:$id' : 'url:$url',
    );
  }

  /// Whether [tmdbId] lives in TMDB's TV namespace. The `zm://tv|movie`
  /// link kind is the canonical identity and wins over [tmdbIsTv]:
  /// saved series are known to carry the flag false while their link
  /// says `zm://tv/...` (see TitleLogoService), and trusting the lost
  /// flag puts the id in the movie namespace, where it both misses
  /// its own twin and can collide with an unrelated film. Only when
  /// no link kind spells it does the flag decide.
  bool get tmdbNamespaceIsTv {
    for (final raw in <String>[url, id]) {
      const prefix = 'zm://';
      if (!raw.startsWith(prefix)) continue;
      final rest = raw.substring(prefix.length);
      final slash = rest.indexOf('/');
      if (slash <= 0) continue;
      final kind = rest.substring(0, slash);
      if (kind == 'tv') return true;
      if (kind == 'movie') return false;
    }
    return tmdbIsTv;
  }

  @override
  List<Object?> get props => [
    savedFrom,
    id,
    title,
    englishTitle,
    cover,
    coverHeaders,
    banner,
    titleLogo,
    posterShape,
    landscapePoster,
    url,
    type,
    sourceId,
    quality,
    subCount,
    dubCount,
    malId,
    anilistId,
    tmdbId,
    tmdbIsTv,
    imdbId,
    genres,
    tags,
    creators,
    status,
    score,
    releaseYear,
    isAdult,
  ];
}

/// A catalogue page keeps its paging signal even when client-side filters
/// remove every item from that page.
final class MediaItemPage {
  const MediaItemPage({required this.items, required this.hasMore});

  final List<MediaItem> items;
  final bool hasMore;
}

/// Decorations source catalogues routinely bolt onto a title — a year,
/// season/part/episode markers, "Watch ... Online" wrapper words, quality or
/// audio tags — that carry no identifying information. [titleMatches] strips
/// these from both sides before comparing, so "Reacher" matches "Reacher
/// (2022)" / "Reacher Season 1" / "Watch Reacher Online" without loosening
/// the check itself: it's still whole-string equality afterwards, never
/// containment, so "The Reluctant Preacher" (no decorations to strip) still
/// misses "Reacher".
final RegExp _titleDecorations = RegExp(
  r'\b(?:'
  r'(?:19|20)\d{2}' // year: 2022, 2026...
  r'|s\d{1,2}(?:e\d{1,3})?' // s01, s01e02
  r'|season\s*\d+|part\s*\d+|episode\s*\d+'
  r'|watch|online|full\s*movie|free'
  r'|dual\s*audio|multi\s*audio'
  r'|\d{3,4}p|4k|hd|cam|hdrip|webrip|bluray'
  r')\b',
  caseSensitive: false,
);

String _stripTitleDecorations(String s) => s.replaceAll(_titleDecorations, ' ');

/// Noise a source bolts onto a title that carries no identity at all: wrapper
/// words and quality/audio tags. Deliberately NOT the year or the
/// season/part markers — see [titleIdentityMatches].
final RegExp _titleNoise = RegExp(
  r'\b(?:'
  r'watch|online|full\s*movie|free'
  r'|dual\s*audio|multi\s*audio'
  r'|\d{3,4}p|4k|hd|cam|hdrip|webrip|bluray'
  r')\b',
  caseSensitive: false,
);

/// Whether [m] is the SAME TITLE as [wanted], strictly enough to treat the two
/// as one identity.
///
/// [titleMatches] strips the year and season/part markers before comparing,
/// which is right when hunting a KNOWN title on a source: "Reacher" should
/// find "Reacher Season 1". It is wrong in the other direction. Accepting a
/// source's "Attack on Titan Season 3" as the catalogue's "Attack on Titan"
/// would file that show's progress under season 1 and scrobble the wrong
/// entry, and a remake would inherit the original's identity. So here those
/// markers ARE part of the name and only the noise words come off.
///
/// A MAL id still wins outright: it is an exact identity, decorations or not.
bool titleIdentityMatches(MediaItem m, String wanted, {MalId? wantedMalId}) {
  if (wantedMalId != null && m.malId != null && m.malId == wantedMalId) {
    return true;
  }
  final want = normalizeTitle(wanted.replaceAll(_titleNoise, ' '));
  if (want.isEmpty) return false;
  final title = normalizeTitle(m.title.replaceAll(_titleNoise, ' '));
  final english = m.englishTitle == null
      ? null
      : normalizeTitle(m.englishTitle!.replaceAll(_titleNoise, ' '));
  return want == title || (english != null && want == english);
}

/// Whether [m] is the title being looked for: same MAL id, or a normalized
/// title (or English title) equal to [wanted], [altTitle], or one of
/// [metadataAliases] once decorations (see [_stripTitleDecorations]) are
/// stripped from both sides. This is the acceptance rule [bestTitleMatch]
/// ranks by, exposed so callers that must reject its fallback-to-first-result
/// can apply the same test.
bool titleMatches(
  MediaItem m,
  String wanted, {
  String? altTitle,
  Iterable<String> metadataAliases = const [],
  MalId? wantedMalId,
}) {
  if (wantedMalId != null && m.malId != null && m.malId == wantedMalId) {
    return true;
  }
  final wants = <String>{
    normalizeTitle(_stripTitleDecorations(wanted)),
    if (altTitle != null && altTitle.isNotEmpty)
      normalizeTitle(_stripTitleDecorations(altTitle)),
    for (final alias in metadataAliases)
      if (alias.isNotEmpty) normalizeTitle(_stripTitleDecorations(alias)),
  }..removeWhere((s) => s.isEmpty);
  final title = normalizeTitle(_stripTitleDecorations(m.title));
  final english = m.englishTitle == null
      ? null
      : normalizeTitle(_stripTitleDecorations(m.englishTitle!));
  return wants.contains(title) || (english != null && wants.contains(english));
}

/// Pick the search result that best matches a tapped relation / work. Prefers a
/// [MediaItem.malId] match, then an exact normalized match against the result's
/// title/englishTitle using [wanted], [altTitle], and [metadataAliases], else
/// the first result.
///
/// The alt title matters because metadata APIs return English titles while many
/// sources index by Romaji — tapping "Mushoku Tensei: Jobless Reincarnation
/// Season 2 Part 2" must still find the source's "Mushoku Tensei II: Isekai
/// Ittara Honki Dasu Part 2". Returns null only when [results] is empty.
///
/// The malId pass and the title pass stay separate (rather than one loop
/// calling [titleMatches] once per item) so a malId match anywhere in
/// [results] still wins over a title match on an earlier item.
MediaItem? bestTitleMatch(
  List<MediaItem> results,
  String wanted, {
  String? altTitle,
  Iterable<String> metadataAliases = const [],
  MalId? wantedMalId,
}) {
  if (results.isEmpty) return null;
  if (wantedMalId != null) {
    for (final m in results) {
      if (m.malId != null && m.malId == wantedMalId) return m;
    }
  }
  for (final m in results) {
    if (titleMatches(
      m,
      wanted,
      altTitle: altTitle,
      metadataAliases: metadataAliases,
    )) {
      return m;
    }
  }
  return results.first;
}

/// Accented letters folded to their plain form. Stripping non-alphanumerics
/// DELETES an accent rather than folding it, so "Pokémon" became `pokmon` and
/// could never equal a source's "Pokemon" (`pokemon`) — the same title, never
/// matching. Only the Latin-1 range that actually shows up in titles.
const Map<String, String> _foldedLetters = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'ā': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ī': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ø': 'o',
  'ō': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ū': 'u',
  'ñ': 'n',
  'ç': 'c',
  'ý': 'y',
  'ÿ': 'y',
  'ß': 'ss',
  'æ': 'ae',
  'œ': 'oe',
};

/// Fullwidth Latin letters/digits folded to plain ASCII (`Ｔｉｔｌｅ １２３`
/// reads as `Title 123`): a source spelling a title or genre in fullwidth
/// Latin is spelling the same words, not different ones. Only the
/// fullwidth Latin/digit blocks fold; kana, kanji and hangul pass through
/// untouched.
String foldFullwidthLatin(String s) => String.fromCharCodes(
      s.runes.map(
        (r) => switch (r) {
          >= 0xff21 && <= 0xff3a => r - 0xff21 + 0x61,
          >= 0xff41 && <= 0xff5a => r - 0xff41 + 0x61,
          >= 0xff10 && <= 0xff19 => r - 0xff10 + 0x30,
          _ => r,
        },
      ),
    );

/// Lowercase + strip non-letter/number characters, for tolerant title matching.
///
/// Three things happen before the strip, all for the same reason: the strip
/// DELETES what it doesn't understand, which silently turns a title into
/// something that can never equal the same title written slightly differently.
///
///  - `&` is spelled out, because sources write it both ways ("Above & Below"
///    vs "Above and Below"); dropping it gives `abovebelow` vs `aboveandbelow`.
///  - Accents are folded (see [_foldedLetters]); dropping them gives `pokmon`.
///  - Fullwidth Latin is folded (see [foldFullwidthLatin]); without it
///    `Ｔｉｔｌｅ` and `Title` are different identities.
String normalizeTitle(String s) {
  var out =
      foldFullwidthLatin(s).toLowerCase().replaceAll(RegExp(r'[&＆﹠]'), 'and');
  _foldedLetters.forEach((accented, plain) {
    if (out.contains(accented)) out = out.replaceAll(accented, plain);
  });
  return out.replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');
}
