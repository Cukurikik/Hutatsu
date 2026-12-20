/// Library-list row model, extracted from features/home (audit R19)
/// so core prefs/collections can sort and evaluate entries without
/// importing features. my_list_cubit re-exports it.
library;

import 'media_item.dart';
import 'watch_status.dart';

/// One My List row: the title plus its library status (null = saved without a
/// status, e.g. a legacy bookmark).
class MyListEntry {
  const MyListEntry(
    this.item,
    this.status, {
    this.progress,
    this.score,
    this.tmdbIsTv = false,
    this.updatedAt,
    this.customLists = const [],
    this.isPrivate = false,
    this.totalEpisodes,
    this.nextAiringEpisode,
    this.isUnreleased = false,
  });
  final MediaItem item;
  final WatchStatus? status;

  /// Episodes watched / user score — populated only for tracker lists (AniList /
  /// MAL / Simkl), which read these back per entry. Always null for the own list.
  final int? progress;
  final double? score;

  /// Released/total counts for the behind badge — populated only for tracker
  /// lists (AniList reports both, MAL/Simkl report totals). Null on the own
  /// list, which carries no watched counts either — those cards never chip.
  final int? totalEpisodes;
  final int? nextAiringEpisode;

  /// The catalogue hasn't released this title yet — the card says "Soon"
  /// instead of nothing. Only set when a tracker actually reports it.
  final bool isUnreleased;

  /// When the tracker last changed this entry — drives the "Last updated"
  /// sort. Null for the own list, which keeps no such timestamp.
  final DateTime? updatedAt;

  /// AniList's OWN custom lists this entry is in. Empty everywhere else —
  /// MAL and Simkl have no such concept. Not the app's local categories.
  final List<String> customLists;
  final bool isPrivate;

  /// Simkl movies/TV are resolved by TMDB id; this marks TV shows so an edit
  /// writes to the right Simkl bucket. False for anime and the own list.
  final bool tmdbIsTv;
}

