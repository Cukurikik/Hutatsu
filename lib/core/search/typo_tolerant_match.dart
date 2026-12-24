/// Typo-tolerant title matching for saved searches (audit B9).
///
/// Pure and local: no network, no index service. A saved query such
/// as "frieren" must still find "Frieren", and "attack on titna"
/// (transposed letters) must still find "Attack on Titan", without
/// loosening matching so far that short or numeric tokens match
/// everything ("2" must never typo-match "3", "a" must never match
/// every title containing a one-letter word).
///
/// Normalisation reuses [normalizeTitle] per token, so accents,
/// fullwidth Latin and `&`/`and` fold exactly the way the rest of
/// the app folds titles — one folding rule, never a second one.
library;

import '../models/media_item.dart' show normalizeTitle;

/// Tokens of [text] after the app's title folding: split on
/// anything that is not a letter/number, fold each piece, drop
/// empties. Order and duplicates are preserved for the query side;
/// callers that need a set build one.
List<String> searchTokens(String text) {
  final out = <String>[];
  for (final piece in text.split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))) {
    if (piece.isEmpty) continue;
    final folded = normalizeTitle(piece);
    if (folded.isNotEmpty) out.add(folded);
  }
  return out;
}

/// Edit budget for one token, by length. Short tokens get no
/// budget: at three letters a one-edit neighbour is usually a
/// different word ("cat"/"bat"), and saved-search alerts must not
/// fire on a different title. Numeric tokens never get a budget —
/// a season/part number is an identity, not a spelling.
int typoBudgetFor(String token) {
  if (token.length <= 3) return 0;
  if (RegExp(r'^\p{N}+$', unicode: true).hasMatch(token)) return 0;
  if (token.length <= 6) return 1;
  return 2;
}

/// Damerau–Levenshtein distance (insert/delete/substitute/adjacent
/// transposition), bounded: returns a value greater than [max] as
/// soon as the distance is proven to exceed it, so long titles
/// stay cheap. Exact when the result is `<= max`.
int boundedEditDistance(String a, String b, int max) {
  // A negative budget is invalid input, never an exact match:
  // fail closed with a positive sentinel so no caller can read
  // distance 0 (or a negative value) as within budget.
  if (max < 0) return 1;
  if (a == b) return 0;
  final la = a.length;
  final lb = b.length;
  if ((la - lb).abs() > max) return max + 1;
  if (la == 0) return lb;
  if (lb == 0) return la;
  var prevPrev = List<int>.filled(lb + 1, 0);
  var prev = List<int>.generate(lb + 1, (j) => j);
  for (var i = 1; i <= la; i++) {
    final cur = List<int>.filled(lb + 1, 0)..[0] = i;
    var rowMin = cur[0];
    for (var j = 1; j <= lb; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      var best = prev[j] + 1; // delete
      final insert = cur[j - 1] + 1;
      if (insert < best) best = insert;
      final substitute = prev[j - 1] + cost;
      if (substitute < best) best = substitute;
      if (i > 1 &&
          j > 1 &&
          a[i - 1] == b[j - 2] &&
          a[i - 2] == b[j - 1]) {
        final transpose = prevPrev[j - 2] + 1;
        if (transpose < best) best = transpose;
      }
      cur[j] = best;
      if (best < rowMin) rowMin = best;
    }
    if (rowMin > max) return max + 1;
    prevPrev = prev;
    prev = cur;
  }
  return prev[lb];
}

/// How well one query token matches one title token, 0..1.
/// Exact is 1, a prefix (query is a prefix of the title token, at
/// least 3 chars) is 0.9, and a within-budget typo decays with the
/// distance spent. Everything else is 0 — no partial credit for
/// merely sharing letters.
double tokenMatchScore(String queryToken, String titleToken) {
  if (queryToken.isEmpty || titleToken.isEmpty) return 0;
  if (queryToken == titleToken) return 1;
  // Numeric tokens are identities (see typoBudgetFor): a numeric
  // prefix such as 202 must not match 2024, or a saved search for
  // one season/year alerts on another. Exact numeric equality
  // above still scores 1.
  if (queryToken.length >= 3 &&
      !RegExp(r'^\p{N}+$', unicode: true).hasMatch(queryToken) &&
      titleToken.startsWith(queryToken)) {
    return 0.9;
  }
  final budget = typoBudgetFor(queryToken);
  if (budget == 0) return 0;
  final distance = boundedEditDistance(queryToken, titleToken, budget);
  if (distance > budget) return 0;
  return 1 - 0.25 * distance;
}

/// Score of [query] against one title spelling, 0..1: every query
/// token must match some title token (best pairing per query
/// token), averaged. A query token with no match makes the whole
/// score 0 — a saved search for "attack titan" must not alert on
/// "Attack on …" something else. Extra title tokens are free
/// (titles carry season/year noise the query never typed).
double typoMatchScore(String query, String title) {
  final queryTokens = searchTokens(query);
  if (queryTokens.isEmpty) return 0;
  final titleTokens = searchTokens(title);
  if (titleTokens.isEmpty) return 0;
  var total = 0.0;
  for (final qt in queryTokens) {
    var best = 0.0;
    for (final tt in titleTokens) {
      final score = tokenMatchScore(qt, tt);
      if (score > best) best = score;
      if (best == 1) break;
    }
    if (best == 0) return 0;
    total += best;
  }
  return total / queryTokens.length;
}

/// Best score of [query] across a title and its alternative
/// spellings (English/romaji), 0 when none match.
double typoMatchScoreAny(String query, Iterable<String> titles) {
  var best = 0.0;
  for (final title in titles) {
    final score = typoMatchScore(query, title);
    if (score > best) best = score;
    if (best == 1) break;
  }
  return best;
}

/// One ranked candidate from [rankTypoTolerant].
final class TypoRanked<T> {
  const TypoRanked(this.item, this.score, this.index);

  final T item;

  /// 0..1, see [typoMatchScore].
  final double score;

  /// Position in the input, the deterministic tie-break.
  final int index;
}

/// Rank [items] against [query], best first, dropping non-matches.
/// Ties keep input order, so the same catalogue always ranks the
/// same way. [minScore] defaults to requiring every query token to
/// match with at most the full typo budget spent on each.
List<TypoRanked<T>> rankTypoTolerant<T>(
  String query,
  List<T> items, {
  required Iterable<String> Function(T item) titlesOf,
  double minScore = 0.5,
  int? cap,
}) {
  final ranked = <TypoRanked<T>>[];
  for (var i = 0; i < items.length; i++) {
    final score = typoMatchScoreAny(query, titlesOf(items[i]));
    if (score >= minScore && score > 0) {
      ranked.add(TypoRanked(items[i], score, i));
    }
  }
  ranked.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : a.index.compareTo(b.index);
  });
  if (cap != null && ranked.length > cap) {
    return ranked.sublist(0, cap < 0 ? 0 : cap);
  }
  return ranked;
}
