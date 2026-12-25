import 'episode.dart';

/// An episode/chapter number fit to filter, sort and label by, or null
/// when the row is numberless: missing, non-finite (Infinity/NaN, which
/// double.tryParse happily produces from source text), negative, or past
/// the repo's episode bound of 99999 (ReleaseSchedule / episode_title).
/// Junk numbers must not leak through as a fake identity: a negative
/// pins itself first in every sort and labels itself "-3", and a huge
/// integral saturates toInt() into 9223372036854775807. Fractional
/// numbers inside the range (a 1.5 special) stay exact.
double? _validEpisodeNumber(double? n) =>
    (n != null && n.isFinite && n >= 0 && n <= 99999) ? n : null;

/// CloudStream-style chunk size for long season navigation (1–50, 51–100, …).
const kEpisodeRangeChunk = 50;

/// Filters [episodes] by a case-insensitive substring [query] over each
/// episode's title and number. An empty/whitespace query returns the list
/// unchanged. A whole-number match ignores the trailing `.0` (so "12" matches
/// episode `12.0`, and "1.5" matches `1.5`).
List<Episode> filterEpisodes(List<Episode> episodes, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return episodes;
  return episodes.where((e) {
    if (e.title.toLowerCase().contains(q)) return true;
    final n = _validEpisodeNumber(e.number);
    // A junk number is numberless here: it can never be what a numeric
    // query means, so only the title can match.
    if (n != null) {
      final s = n == n.roundToDouble() ? n.toInt().toString() : n.toString();
      if (s.contains(q)) return true;
    }
    return false;
  }).toList();
}

/// Display order for an episode/chapter list.
enum EpisodeSortDirection { ascending, descending }

/// Orders [episodes] by episode/chapter number in [direction].
///
/// Sources do not all hand over an ascending list (some reading sources are
/// newest-first), so "ascending" cannot just mean "source order" and
/// "descending" cannot just mean "reversed". The sort key is the number when
/// the source reports one; a numberless row keeps its list position as the
/// key, which is the same fallback its row label uses. Ties (the same chapter
/// from several scanlation groups, a 12 and a 12.0) keep source order in
/// BOTH directions — reversing duplicates would shuffle groups for no gain.
/// Stable: Dart's [List.sort] is not, so the original index breaks ties.
List<Episode> sortEpisodesSmart(
  List<Episode> episodes,
  EpisodeSortDirection direction,
) {
  final indexed = <(int, Episode)>[
    for (var i = 0; i < episodes.length; i++) (i, episodes[i]),
  ];
  double keyOf((int, Episode) entry) {
    final n = _validEpisodeNumber(entry.$2.number);
    // Junk numbers sort by list position, like numberless rows: their
    // keys would pin the row to an end in both directions.
    return n ?? (entry.$1 + 1).toDouble();
  }
  indexed.sort((a, b) {
    final byKey = keyOf(a).compareTo(keyOf(b));
    if (byKey != 0) {
      return direction == EpisodeSortDirection.ascending ? byKey : -byKey;
    }
    return a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

/// Only the episodes/chapters not yet finished, per [isFinished] (local mark
/// merged with tracker progress by the caller). Partly-watched rows stay:
/// they are exactly what a catch-up filter is for. Unavailable rows stay
/// too — "not out yet" is honest information, not a finished episode.
List<Episode> filterUnfinished(
  List<Episode> episodes,
  bool Function(Episode) isFinished,
) => [
  for (final e in episodes)
    if (!isFinished(e)) e,
];

/// The season [delta] steps from [current] in the sorted [seasons], or null
/// at either end (no wrap-around: jumping from the last season back to the
/// first on one more press would be a surprise, not a shortcut).
int? adjacentSeason(List<int> seasons, int current, int delta) {
  final sorted = [...seasons]..sort();
  final at = sorted.indexOf(current);
  if (at < 0) return null;
  final next = at + delta;
  if (next < 0 || next >= sorted.length) return null;
  return sorted[next];
}

/// How many range chips a list of [total] episodes needs.
int episodeRangeCount(int total) => (total / kEpisodeRangeChunk).ceil();

/// Which range chip holds [localIndex] in the filtered list (-1 → 0).
int episodeRangeIndex(int localIndex, {int? total, bool reversed = false}) {
  if (localIndex < 0) return 0;
  if (!reversed || total == null) return localIndex ~/ kEpisodeRangeChunk;
  // Descending, the first (highest-numbered) range holds the remainder
  // (120 -> 101-120, then 51-100, 1-50) so later ranges align to whole
  // chunks. An exact multiple has no remainder: its first range is a
  // full chunk (100 -> 51-100, then 1-50), never length 0, which used
  // to land every index in range 0. Same rule as [episodeRangeSlice].
  final remainder = total % kEpisodeRangeChunk;
  final firstRangeLength = remainder == 0 ? kEpisodeRangeChunk : remainder;
  if (localIndex < firstRangeLength) return 0;
  return 1 + (localIndex - firstRangeLength) ~/ kEpisodeRangeChunk;
}

/// Position for a 1-based episode number when the source omits episode
/// numbers and the row falls back to its list position.
int episodePositionForNumber(int number, int total, {bool reversed = false}) =>
    reversed ? total - number : number - 1;

/// Inclusive [start], exclusive [end] slice bounds for [rangeIndex].
({int start, int end}) episodeRangeSlice(
  int rangeIndex,
  int total, {
  bool reversed = false,
}) {
  if (reversed) {
    final remainder = total % kEpisodeRangeChunk;
    final firstRangeLength = remainder == 0 ? kEpisodeRangeChunk : remainder;
    final index = rangeIndex.clamp(0, episodeRangeCount(total));
    final start =
        (index == 0 ? 0 : firstRangeLength + (index - 1) * kEpisodeRangeChunk)
            .clamp(0, total);
    final end = (start + (index == 0 ? firstRangeLength : kEpisodeRangeChunk))
        .clamp(0, total);
    return (start: start, end: end);
  }
  final start = (rangeIndex * kEpisodeRangeChunk).clamp(0, total);
  final end = (start + kEpisodeRangeChunk).clamp(0, total);
  return (start: start, end: end);
}

/// Display label for a range chip, e.g. `1–50` or `51–60`.
String episodeNumLabel(Episode e, int fallback) {
  final n = _validEpisodeNumber(e.number);
  // Junk numbers fall back like numberless rows. A fractional number
  // labels exactly ("1.5"), never truncated into the episode before it.
  if (n == null) return fallback.toString();
  return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
}

String episodeRangeLabel(
  List<Episode> episodes,
  int rangeIndex, {
  bool reversed = false,
  int Function(Episode)? fallbackNumber,
}) {
  final total = episodes.length;
  if (total == 0) return '';
  final safeRangeIndex = rangeIndex.clamp(0, episodeRangeCount(total) - 1);
  final slice = episodeRangeSlice(safeRangeIndex, total, reversed: reversed);
  final start = slice.start;
  final end = slice.end - 1;
  final fallbackStart =
      fallbackNumber?.call(episodes[start]) ??
      (reversed ? total - start : start + 1);
  final fallbackEnd =
      fallbackNumber?.call(episodes[end]) ?? (reversed ? total - end : end + 1);
  return '${episodeNumLabel(episodes[start], fallbackStart)}'
      '–${episodeNumLabel(episodes[end], fallbackEnd)}';
}

/// Identity index of [episodes]: episode object -> its position, built once
/// per build so a row/card lookup is O(1) instead of an O(n) `indexOf`
/// scan per visible row (measured on hutatsu-box6, n=1100, 50-row chunk:
/// indexOf per row 1.195-1.226 ms/build vs identity map build + 50
/// lookups 0.095-0.105 ms/build; an equality-keyed map was no faster than
/// indexOf because Episode's Equatable hash walks all 14 props).
///
/// Identity is exact for the Detail lists: the visible rows are derived
/// from the full list by filtering / reversing / slicing, which keep the
/// same episode objects. [episodeIndexOf] falls back to the equality
/// `indexOf` on an identity miss (a reconstructed equal episode), so the
/// only difference from plain `indexOf` is a list holding two distinct
/// but fully-equal episode objects: each row now resolves to its own
/// position instead of both resolving to the first (same id/url either
/// way, so the episode that opens is unchanged).
Map<Episode, int> episodeIdentityIndexes(List<Episode> episodes) {
  final indexes = Map<Episode, int>.identity();
  for (var i = 0; i < episodes.length; i++) {
    indexes.putIfAbsent(episodes[i], () => i);
  }
  return indexes;
}

/// Position of [episode] in [episodes] via a prebuilt
/// [episodeIdentityIndexes] map, falling back to equality `indexOf`
/// (-1 when absent, exactly like `List.indexOf`).
int episodeIndexOf(
  Map<Episode, int> indexes,
  List<Episode> episodes,
  Episode episode,
) => indexes[episode] ?? episodes.indexOf(episode);
