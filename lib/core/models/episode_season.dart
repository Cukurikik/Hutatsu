// Season helpers for episode lists (extracted from DetailCubit so
// player/downloads can use them without importing the detail module;
// detail_cubit re-exports these for existing callers).
import 'episode.dart';

/// A season a source can plausibly report: 0 is specials (the downloads
/// queue keeps season 0 rows) and 999 is the detail ceiling the
/// handoff/restoration clamps already apply. Outside that is junk data:
/// a negative or six-figure season used to reach [seasonsOf] verbatim and
/// turn a single-season list into a fake multi-season picker.
int? _validSeason(int? season) =>
    (season != null && season >= 0 && season <= 999) ? season : null;

/// Parse the season number from the start of an episode title.
/// Returns null if no such prefix exists.
/// E.g. "S1 E3 - Attack" gives 1; "Episode 5" gives null.
int? parseSeason(String title) {
  final m = RegExp(r'^S(\d+)').firstMatch(title.trim());
  if (m == null) return null;
  return _validSeason(int.tryParse(m.group(1)!));
}

/// The season an episode belongs to: the source-reported field when present
/// (CloudStream sets it per episode), else parsed from the title's `S<n>`
/// prefix. Sources that report neither are treated as single-season.
int? seasonOf(Episode ep) => _validSeason(ep.season) ?? parseSeason(ep.title);

/// Derive the set of seasons present in the episode list.
///
/// An episode that reports no season counts as season 1 — the same `?? 1` the
/// download sheet and the player's episode panel already apply. Skipping it
/// was fine while a list was all-or-nothing, and wrong once the two got mixed:
/// a TMDB series merges the source's rows (only CloudStream reports a season)
/// with the catalogue's tail rows (always seasoned), so the set came back
/// {2, 3} and season 1 — every episode that could actually be played — wasn't
/// in the picker at all.
///
/// A list where nothing reports a season now gives {1} rather than {}. Every
/// caller reads it the same way: they all ask whether there is MORE than one.
Set<int> seasonsOf(List<Episode> eps) {
  final result = <int>{};
  for (final ep in eps) {
    result.add(seasonOf(ep) ?? 1);
  }
  return result;
}

/// The episodes in [season], counting a missing season as 1 — see [seasonsOf].
///
/// Shared by the phone and TV episode lists. They each had their own copy of
/// this line and both were missing the `?? 1`, which is how a season-less
/// episode ended up in no season at all instead of the first one.
List<Episode> episodesInSeason(List<Episode> eps, int season) => [
  for (final e in eps)
    if ((seasonOf(e) ?? 1) == season) e,
];
