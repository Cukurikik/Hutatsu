import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:hutatsu/core/null_if_empty.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

part 'episode.g.dart';

/// A scanlation group name fit to show, or null when there isn't really one.
///
/// Sources don't reliably use an empty string for "no group": one Mihon source
/// sets the field to a single ZERO WIDTH SPACE (U+200B). Dart's `trim()` won't
/// touch it — Unicode doesn't call it whitespace — so it survives as a
/// non-empty name and renders as an invisible chip and a stray leading `·` on
/// every chapter row. Strip the invisible characters first, then decide.
///
/// Use this for DISPLAY only. `episodeFromSChapter` folds the RAW value into
/// the chapter id to keep two groups' releases apart, and normalising there
/// would rewrite existing ids and lose people's read progress.
String? scanlatorLabel(String? raw) {
  if (raw == null) return null;
  // Zero-width space/non-joiner/joiner, BOM, and the LTR/RTL marks — all
  // invisible, all things sources leave lying around in a "blank" field.
  final cleaned = raw.replaceAll(RegExp(r'[\u200B-\u200F\uFEFF]'), '').trim();
  return cleaned.nullIfEmpty;
}

/// One episode within a series. The video-native analogue of Sozo Read's
/// `Chapter` — same wire keys (`id/title/number/url/date`) plus two video
/// extras.
@JsonSerializable()
final class Episode extends Equatable {
  final EntityId id;
  final String title;
  final double? number;
  final WebUrl url;
  final String? date;
  final ImageUrl? thumbnail;

  @JsonKey(defaultValue: false)
  final bool filler;

  /// Season number when the source reports one per episode (CloudStream does).
  /// Null for sources that don't — season is then derived from the title
  /// prefix. Not serialized: the detail screen always fetches episodes fresh,
  /// so this never needs to survive a JSON round-trip.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final int? season;

  /// Per-episode synopsis (AniZip/TMDB); null when unknown. Not serialized —
  /// episodes are always fetched fresh, like [season].
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? description;

  /// Real episode title from AniZip/TMDB, shown when the source only gives a
  /// generic "Episode N". Not serialized.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? metaTitle;

  /// Which scanlation group released this chapter (manga; a couple of novel
  /// sources too). Null for anime and for sources that don't say.
  ///
  /// Several groups routinely release the SAME chapter number, which is why a
  /// chapter list can show 1, 1, 2, 2 — they're genuinely different chapters,
  /// not duplicates. The group was already folded into [id] to keep their read
  /// progress apart; this is the same value kept as a display field so the row
  /// can name it and the list can filter by it. Not serialized, like [season].
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? scanlator;

  /// Per-episode rating (0–10, AniZip/TMDB) and runtime in minutes. Not
  /// serialized — filled fresh on each detail load, like [description].
  @JsonKey(includeFromJson: false, includeToJson: false)
  final double? rating;
  @JsonKey(includeFromJson: false, includeToJson: false)
  final int? runtimeMinutes;

  /// A short, already-worded reason this can't be played yet — "Airs 12 Sep",
  /// "Not out yet", "Not on HiAnime" — or null when there's nothing to say.
  ///
  /// One string rather than a flag plus a cause, because only the catalogue
  /// layer can tell those cases apart and the UI has nothing to add. The
  /// wording is deliberately precise about WHAT WE CHECKED: when the tracker
  /// knows the episode hasn't aired we say so, and otherwise we name the one
  /// source we asked rather than claiming that nothing anywhere has it —
  /// [MetadataRepository.detail] only ever asks the matched source. Finding
  /// out about the rest is the 23-second sweep this avoids; the viewer can
  /// still ask for it from the row.
  ///
  /// Not serialized, like [season]: episode lists are always fetched fresh.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? unavailable;

  /// False only when something concrete is known to be in the way. True
  /// whenever we don't know, which includes every source-supplied list and
  /// every title with no source matched yet.
  bool get available => unavailable == null;

  const Episode({
    required this.id,
    required this.title,
    this.number,
    required this.url,
    this.date,
    this.thumbnail,
    this.filler = false,
    this.season,
    this.scanlator,
    this.description,
    this.metaTitle,
    this.rating,
    this.runtimeMinutes,
    this.unavailable,
  });

  factory Episode.fromJson(Map<String, dynamic> json) =>
      _$EpisodeFromJson(json);
  Map<String, dynamic> toJson() => _$EpisodeToJson(this);

  Episode copyWith({
    String? title,
    String? description,
    String? metaTitle,
    ImageUrl? thumbnail,
    String? date,
    double? rating,
    int? runtimeMinutes,
    int? season,
    String? unavailable,
  }) => Episode(
        id: id,
        title: title ?? this.title,
        number: number,
        url: url,
        date: date ?? this.date,
        thumbnail: thumbnail ?? this.thumbnail,
        filler: filler,
        season: season ?? this.season,
        scanlator: scanlator,
        description: description ?? this.description,
        metaTitle: metaTitle ?? this.metaTitle,
        rating: rating ?? this.rating,
        runtimeMinutes: runtimeMinutes ?? this.runtimeMinutes,
        unavailable: unavailable ?? this.unavailable,
      );

  @override
  List<Object?> get props => [
        id,
        title,
        number,
        url,
        date,
        thumbnail,
        filler,
        season,
        scanlator,
        description,
        metaTitle,
        rating,
        runtimeMinutes,
        unavailable,
      ];
}

/// Where [ep] sits inside its OWN season, 1-based — or null when that can't be
/// answered ([ep] reports no season, or isn't in [eps]).
///
/// Needed because [Episode.number] is whatever the source calls the episode,
/// and sources disagree. Reacher's season 3 on one source is numbered 17-24,
/// continuing from season 2 rather than restarting; on another it's 1-8. Both
/// are "episode 3 of season 3" to anything that stores seasons separately, and
/// sending 19 there records an episode the season doesn't have.
///
/// Counts by position rather than arithmetic on [Episode.number]: specials and
/// gaps make "first number in the season" an unreliable offset, and a list is
/// what every caller already has.
int? seasonEpisodeOf(List<Episode> eps, Episode ep) {
  final season = ep.season;
  // Same plausibility ceiling seasonOf/seasonsOf apply (0 is specials,
  // 999 the detail ceiling): an impossible season has no position
  // within it to persist or send, so it answers like a missing one
  // instead of counting inside the junk group.
  if (season == null || season < 0 || season > 999) return null;
  var n = 0;
  for (final e in eps) {
    if (e.season != season) continue;
    n++;
    if (e.id == ep.id) return n;
  }
  return null;
}

/// The episode a handoff/deep link asked to land on, inside
/// [seasonEps] (already filtered to the link's season): exact
/// [episodeId] first, then exact [episodeNumber]. Ids are
/// source-local, so a recipient resolving the same title
/// through a different source has different ids for the same
/// episode — the number is what survives that. Null when the
/// list carries neither (not loaded yet, or the episode is
/// gone); callers keep the id/number and re-resolve when the
/// list lands. Never guesses a nearest episode: landing on
/// the wrong one is worse than landing on none.
Episode? resolveLinkedEpisode(
  List<Episode> seasonEps, {
  String? episodeId,
  double? episodeNumber,
}) {
  if (episodeId != null) {
    for (final e in seasonEps) {
      if (e.id == episodeId) return e;
    }
  }
  if (episodeNumber != null) {
    for (final e in seasonEps) {
      if (e.number == episodeNumber) return e;
    }
  }
  return null;
}
