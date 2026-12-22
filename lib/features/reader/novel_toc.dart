// Novel table-of-contents search + fast-scrub math (AY17).
//
// The chapter sheet was a plain lazy list: rendering thousands of
// chapters was fine, finding one was not — chapter 3000 meant
// scrolling past 2999 rows. These pure helpers back a search
// field (diacritic-folded, same folding as find-in-chapter) and a
// scrub slider that jumps the list position without opening a
// chapter until the row is actually tapped.
import 'novel_find.dart';

/// Indices of chapters matching [query]. Every whitespace token
/// must match the folded title, the chapter number label, or the
/// 1-based position, so "cafe dragon" and "2718" both work.
/// Empty query returns every index (the unfiltered sheet).
List<int> filterChapterIndices(
  List<String> titles,
  List<double?> numbers,
  String query,
) {
  final tokens = foldForFind(query.trim())
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty) {
    return [for (var i = 0; i < titles.length; i++) i];
  }
  final out = <int>[];
  for (var i = 0; i < titles.length; i++) {
    final n = i < numbers.length ? numbers[i] : null;
    final numberLabel = n == null
        ? ''
        : (n == n.truncateToDouble() ? '${n.toInt()}' : '$n');
    final haystack = '${foldForFind(titles[i])} $numberLabel ${i + 1}';
    if (tokens.every(haystack.contains)) out.add(i);
  }
  return out;
}

/// Row index a scrub [fraction] (0..1) lands on in a list of
/// [count] rows. Clamped, so dragging past either end is safe.
int tocScrubIndex(double fraction, int count) {
  if (count <= 0) return 0;
  final f = fraction.isNaN ? 0.0 : fraction.clamp(0.0, 1.0);
  return (f * (count - 1)).round().clamp(0, count - 1);
}

/// Scrub fraction for [index] in a list of [count] rows — the
/// inverse of [tocScrubIndex], for seeding the slider at the
/// chapter being read.
double tocScrubFraction(int index, int count) {
  if (count <= 1) return 0;
  return (index.clamp(0, count - 1)) / (count - 1);
}
