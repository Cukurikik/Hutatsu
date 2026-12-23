import 'media_item.dart';
import 'watch_status.dart';

/// One entry of a connected tracker's list for one title.
///
/// Lives in core/models (RB6 isi ulang 5): it only carries model
/// types (MediaItem + WatchStatus), and core/models/home_row rows
/// render it — keeping it in core/tracker made models<->tracker a
/// bidirectional module cycle (1 import against 17). core/tracker
/// re-exports this file, so existing tracker importers are
/// unchanged.
class TrackerListItem {
  const TrackerListItem({
    required this.item,
    required this.status,
    this.progress,
    this.score,
    this.tmdbIsTv = false,
    this.updatedAt,
    this.isPrivate = false,
    this.customLists = const [],
    this.totalEpisodes,
    this.nextAiringEpisode,
    this.isUnreleased = false,
  });

  final MediaItem item;
  final WatchStatus status; // planning | watching | completed | paused | dropped

  /// Names of the tracker's OWN custom lists this entry belongs to.
  ///
  /// AniList only — it's the one tracker of the three that has the concept.
  /// MAL's API has no equivalent and Simkl's list names are a fixed set, so
  /// both always leave this empty. Distinct from the app's local categories,
  /// which no tracker ever sees.
  final List<String> customLists;

  final bool isPrivate;

  /// When this entry last changed on the tracker, for the "Last updated" sort.
  ///
  /// Each service words it differently — AniList sends unix seconds, MAL an
  /// ISO string, Simkl the date it was last watched — so it's normalised to a
  /// DateTime here. Null when the service didn't say, which sinks the entry to
  /// the bottom of that sort rather than pretending it's ancient.
  final DateTime? updatedAt;
  final int? progress; // episodes watched (optional, for display)
  final double? score; // user score 0–10 (optional, for display)

  /// For non-anime entries resolved by TMDB id (Simkl movies/TV): whether this
  /// is a TV show, so writes go to the right bucket. Ignored for anime.
  final bool tmdbIsTv;

  /// Total episodes/chapters of the title, when the tracker's list response
  /// happened to carry it. Powers the home rows' progress badges ("EP 4/12")
  /// and the new-episodes count — null simply omits the badge; it is NOT
  /// looked up on demand (no extra requests per row).
  final int? totalEpisodes;

  /// The next episode number that will air, while a show is still airing.
  /// `released = nextAiringEpisode - 1` tells the home rows whether unwatched
  /// episodes exist (released > progress). Null when the tracker didn't say.
  final int? nextAiringEpisode;

  /// The catalogue hasn't released this title yet (AniList NOT_YET_RELEASED).
  /// Lets the library card say "Soon" instead of nothing — no episode count
  /// exists to do arithmetic with. False everywhere the tracker didn't say.
  final bool isUnreleased;
}
