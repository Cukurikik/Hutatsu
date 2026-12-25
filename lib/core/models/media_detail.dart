import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';

import 'detail_metadata_merge.dart';
import 'episode.dart';
import 'media_extras.dart';
import 'provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

part 'media_detail.g.dart';

/// A tracker id states a real identity only as a positive whole
/// number. A fractional, non-finite, zero or negative value names no
/// title, so it reads as unknown (null) — never truncated into a
/// different title's id, and never throwing and crashing the whole
/// detail. A whole double from a JS-shaped payload (`5114.0`) still
/// reads exactly, matching `_trackerIdFromJson` in media_item.dart.
int? _trackerIdFromJson(num? value) {
  if (value is int) return value > 0 ? value : null;
  if (value is double) {
    return (value.isFinite && value > 0 && value == value.truncateToDouble())
        ? value.toInt()
        : null;
  }
  return null;
}

MalId? _malIdFromJson(num? value) {
  final id = _trackerIdFromJson(value);
  return id == null ? null : MalId(id);
}

TmdbId? _tmdbIdFromJson(num? value) {
  final id = _trackerIdFromJson(value);
  return id == null ? null : TmdbId(id);
}

enum MediaStatus {
  @JsonValue('ongoing')
  ongoing,
  @JsonValue('completed')
  completed,
  @JsonValue('hiatus')
  hiatus,
  @JsonValue('cancelled')
  cancelled,
  @JsonValue('unknown')
  unknown,
}

/// Full series detail. The video-native analogue of Sozo Read's
/// `BookDetail` (chapters → episodes, authors → studios).
@JsonSerializable(explicitToJson: true)
final class MediaDetail extends Equatable {
  final EntityId id;
  final String title;
  final String? englishTitle;
  final ImageUrl? cover;
  final Map<String, String>? coverHeaders;

  /// Wide 16:9 art (AniList `bannerImage` / TMDB `backdrop_path`), for the
  /// detail hero. Null outside Z Mode — every existing source keeps
  /// rendering its hero from [cover], exactly as before this field existed.
  final ImageUrl? banner;

  final WebUrl url;
  final String? description;

  @JsonKey(
    unknownEnumValue: MediaStatus.unknown,
    defaultValue: MediaStatus.unknown,
  )
  final MediaStatus status;

  @JsonKey(defaultValue: <String>[])
  final List<String> genres;

  @JsonKey(defaultValue: <String>[])
  final List<String> studios;

  @JsonKey(defaultValue: <Episode>[])
  final List<Episode> episodes;

  /// Cast members (actors / voice actors). Populated by sources that expose
  /// it (e.g. NetMirror's `post.php` cast field); empty for sources that
  /// don't (e.g. AllAnime). Drives the Cast tab.
  @JsonKey(defaultValue: <String>[])
  final List<String> cast;

  /// Release year, when the source provides it. Null otherwise — the meta
  /// line omits the segment rather than inventing a value.
  final String? year;

  final ProviderType type;
  final SourceId sourceId;
  final int? subCount;
  final int? dubCount;

  /// MyAnimeList id, when the source exposes it (anime). Drives tracker sync
  /// (AniList/MAL/Simkl) — the scrobble target and the list-import match key.
  @JsonKey(fromJson: _malIdFromJson)
  final MalId? malId;

  /// TMDB id (movies/series), when the source exposes it. Drives Simkl tracking
  /// for non-anime content; [tmdbIsTv] selects TMDB's movie vs tv namespace.
  @JsonKey(fromJson: _tmdbIdFromJson)
  final TmdbId? tmdbId;
  final bool tmdbIsTv;

  /// IMDb id (e.g. `tt1234567`), when the source exposes it but not a TMDB id.
  /// Also drives Simkl tracking — Simkl accepts an `imdb` id in its ids object.
  final ImdbId? imdbId;

  /// Rich cast (name + role + photo) supplied directly by the source, when it
  /// has one (e.g. CloudStream's `actors`). Runtime-only — never persisted.
  /// When present it feeds the Cast tab directly, skipping id-based enrichment.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final List<CastMember> castMembers;

  /// Related/recommended titles supplied directly by the source (e.g.
  /// CloudStream's `recommendations`). Runtime-only — never persisted. When
  /// present it feeds the Relations tab directly, skipping id-based enrichment.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final List<MediaRelation> relations;

  // ── Metadata extras ───────────────────────────────────────────────────────
  // Everything below comes from a metadata provider and is absent for a
  // source-only title, so every one is nullable or empty rather than
  // defaulted — a missing score must read as "unknown", never as zero.

  /// Average score out of 100.
  final int? score;

  /// AY21 provenance of [score]: the catalogue that published it
  /// (`AniList`, `MAL`, `Simkl`, `TMDB`), or null when unknown.
  /// Runtime-only like [adultFlagReported]: rebuilt from the
  /// catalogue on every load, never persisted, so a reloaded
  /// detail never claims a source it cannot prove.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? scoreSource;

  /// TV / Movie / OVA / ONA / Special / Manga / Novel, as the provider spells
  /// it.
  final String? format;

  /// Minutes per episode.
  final int? durationMins;

  /// When the next episode airs, and which one. Both or neither — a countdown
  /// with no episode number is not worth showing.
  final DateTime? airingAt;
  final int? nextEpisode;

  /// Provenance of [airingAt]: the metadata source that published the
  /// instant (e.g. `AniList`), and when it was fetched. A schedule with
  /// no provenance — a legacy cache entry, a derived guess — is shown as
  /// unknown on Detail, never as a countdown. See ReleaseSchedule.
  final String? scheduleSource;
  final DateTime? scheduleFetchedAt;

  /// AniList's tags, most relevant first. Richer than [genres]: they carry a
  /// percentage and a spoiler flag.
  final List<MediaTag> tags;

  final DateTime? startDate;
  final DateTime? endDate;

  /// What it was adapted from — Manga, Light novel, Original, Game.
  final String? sourceMaterial;

  /// ISO country code. Separates anime from donghua and aeni, which the
  /// format alone does not.
  final String? country;

  /// How many people have it on a list. Ranking signal, not a score.
  final int? popularity;

  /// How many people favourited it. Only AniList publishes this; the other
  /// catalogues leave it null and the row stays hidden.
  final int? favourites;

  /// The title in its own script.
  final String? nativeTitle;

  /// Alternate titles. Shown on the details tab, and useful when matching this
  /// title against a source that files it under another name.
  final List<String> synonyms;

  final bool isAdult;

  /// Whether the catalogue that produced this detail actually
  /// reported an adult flag (AniList `isAdult`, MAL `nsfw`, TMDB
  /// `adult`), as opposed to [isAdult] merely holding its `false`
  /// default. Simkl has no adult field at all, and a payload that
  /// omits the flag proves nothing either — so `isAdult == false`
  /// is only explicit non-adult evidence when this is true. The
  /// metadata merge's knownSafe classification reads it that way;
  /// treating the default as proof would fabricate safe evidence.
  /// Runtime only: rebuilt from the catalogue on every load, and a
  /// persisted detail reloaded without its catalogue stays unknown.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final bool adultFlagReported;

  /// The catalogue knows episodes exist but none are released yet (Stremio
  /// `behaviorHints.hasScheduledVideos`). The detail screen says "not yet
  /// aired" instead of "no episodes" — same empty list, honest reason.
  /// Defaults off; only set by sources that actually report it.
  final bool hasScheduledVideos;

  /// A live channel or event (CloudStream `LiveStreamLoadResponse`). Android
  /// plays these in the native player whatever the player setting says. Runtime
  /// only, like [castMembers]: it comes from the source on every load.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final bool isLive;

  /// Multi-source metadata merge (catalogue + extension + badges)
  /// with per-field provenance and conflicts. Runtime-only, like
  /// [castMembers]: rebuilt on every load, never persisted, and the
  /// UI projects it through the viewer gate before showing any
  /// sensitive field. Null until the repository/cubit attaches it.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final DetailMetadataMerge? metadataMerge;

  const MediaDetail({
    required this.id,
    required this.title,
    this.englishTitle,
    this.cover,
    this.coverHeaders,
    this.banner,
    required this.url,
    this.description,
    this.status = MediaStatus.unknown,
    this.genres = const [],
    this.studios = const [],
    this.episodes = const [],
    this.cast = const [],
    this.year,
    required this.type,
    required this.sourceId,
    this.subCount,
    this.dubCount,
    this.malId,
    this.tmdbId,
    this.tmdbIsTv = false,
    this.imdbId,
    this.castMembers = const [],
    this.relations = const [],
    this.score,
    this.scoreSource,
    this.format,
    this.durationMins,
    this.airingAt,
    this.nextEpisode,
    this.scheduleSource,
    this.scheduleFetchedAt,
    this.tags = const [],
    this.startDate,
    this.endDate,
    this.sourceMaterial,
    this.country,
    this.popularity,
    this.favourites,
    this.nativeTitle,
    this.synonyms = const [],
    this.isAdult = false,
    this.adultFlagReported = false,
    this.hasScheduledVideos = false,
    this.isLive = false,
    this.metadataMerge,
  }) : assert(score == null || (score >= 0 && score <= 100),
            'score is on the 0..100 scale'),
        assert(
            (subCount == null || subCount >= 0) &&
                (dubCount == null || dubCount >= 0) &&
                (durationMins == null || durationMins >= 0) &&
                (nextEpisode == null || nextEpisode >= 0) &&
                (popularity == null || popularity >= 0) &&
                (favourites == null || favourites >= 0),
            'counts, minutes, and episode numbers are never negative');

  factory MediaDetail.fromJson(Map<String, dynamic> json) =>
      _$MediaDetailFromJson(json);
  Map<String, dynamic> toJson() => _$MediaDetailToJson(this);

  MediaDetail copyWith({
    EntityId? id,
    String? title,
    String? englishTitle,
    ImageUrl? cover,
    Map<String, String>? coverHeaders,
    ImageUrl? banner,
    WebUrl? url,
    String? description,
    MediaStatus? status,
    List<String>? genres,
    List<String>? studios,
    List<Episode>? episodes,
    List<String>? cast,
    String? year,
    ProviderType? type,
    SourceId? sourceId,
    int? subCount,
    int? dubCount,
    MalId? malId,
    TmdbId? tmdbId,
    bool? tmdbIsTv,
    ImdbId? imdbId,
    List<CastMember>? castMembers,
    List<MediaRelation>? relations,
    int? score,
    String? scoreSource,
    String? format,
    int? durationMins,
    DateTime? airingAt,
    int? nextEpisode,
    String? scheduleSource,
    DateTime? scheduleFetchedAt,
    List<MediaTag>? tags,
    DateTime? startDate,
    DateTime? endDate,
    String? sourceMaterial,
    String? country,
    int? popularity,
    int? favourites,
    String? nativeTitle,
    List<String>? synonyms,
    bool? isAdult,
    bool? adultFlagReported,
    bool? hasScheduledVideos,
    bool? isLive,
    DetailMetadataMerge? metadataMerge,
  }) => MediaDetail(
    id: id ?? this.id,
    title: title ?? this.title,
    englishTitle: englishTitle ?? this.englishTitle,
    cover: cover ?? this.cover,
    coverHeaders: coverHeaders ?? this.coverHeaders,
    banner: banner ?? this.banner,
    url: url ?? this.url,
    description: description ?? this.description,
    status: status ?? this.status,
    genres: genres ?? this.genres,
    studios: studios ?? this.studios,
    episodes: episodes ?? this.episodes,
    cast: cast ?? this.cast,
    year: year ?? this.year,
    type: type ?? this.type,
    sourceId: sourceId ?? this.sourceId,
    subCount: subCount ?? this.subCount,
    dubCount: dubCount ?? this.dubCount,
    malId: malId ?? this.malId,
    tmdbId: tmdbId ?? this.tmdbId,
    tmdbIsTv: tmdbIsTv ?? this.tmdbIsTv,
    imdbId: imdbId ?? this.imdbId,
    castMembers: castMembers ?? this.castMembers,
    relations: relations ?? this.relations,
    score: score ?? this.score,
    scoreSource: scoreSource ?? this.scoreSource,
    format: format ?? this.format,
    durationMins: durationMins ?? this.durationMins,
    airingAt: airingAt ?? this.airingAt,
    nextEpisode: nextEpisode ?? this.nextEpisode,
    scheduleSource: scheduleSource ?? this.scheduleSource,
    scheduleFetchedAt: scheduleFetchedAt ?? this.scheduleFetchedAt,
    tags: tags ?? this.tags,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    sourceMaterial: sourceMaterial ?? this.sourceMaterial,
    country: country ?? this.country,
    popularity: popularity ?? this.popularity,
    favourites: favourites ?? this.favourites,
    nativeTitle: nativeTitle ?? this.nativeTitle,
    synonyms: synonyms ?? this.synonyms,
    isAdult: isAdult ?? this.isAdult,
    adultFlagReported: adultFlagReported ?? this.adultFlagReported,
    hasScheduledVideos: hasScheduledVideos ?? this.hasScheduledVideos,
    isLive: isLive ?? this.isLive,
    metadataMerge: metadataMerge ?? this.metadataMerge,
  );

  @override
  List<Object?> get props => [
    id,
    title,
    englishTitle,
    cover,
    coverHeaders,
    banner,
    url,
    description,
    status,
    genres,
    studios,
    episodes,
    cast,
    year,
    type,
    sourceId,
    subCount,
    dubCount,
    malId,
    tmdbId,
    tmdbIsTv,
    imdbId,
    castMembers,
    relations,
    score,
    scoreSource,
    format,
    durationMins,
    airingAt,
    nextEpisode,
    scheduleSource,
    scheduleFetchedAt,
    tags,
    startDate,
    endDate,
    sourceMaterial,
    country,
    popularity,
    favourites,
    nativeTitle,
    synonyms,
    isAdult,
    adultFlagReported,
    hasScheduledVideos,
    isLive,
    metadataMerge,
  ];
}

/// One AniList tag: a descriptor with how strongly voters think it applies.
@JsonSerializable()
final class MediaTag extends Equatable {
  const MediaTag({required this.name, this.rank, this.isSpoiler = false})
      : assert(rank == null || (rank >= 0 && rank <= 100),
            'tag rank is a 0..100 percentage');

  factory MediaTag.fromJson(Map<String, dynamic> json) =>
      _$MediaTagFromJson(json);
  Map<String, dynamic> toJson() => _$MediaTagToJson(this);

  final String name;

  /// 0-100: how many voters agree it applies.
  final int? rank;

  /// Spoils the plot. Kept rather than dropped so the page can hide it behind
  /// a tap instead of deciding for the reader.
  final bool isSpoiler;

  @override
  List<Object?> get props => [name, rank, isSpoiler];
}
