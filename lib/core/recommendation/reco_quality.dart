/// Recommendation quality: NDCG evaluation, diversity re-ranking
/// and honest cold-start handling (audit B9).
///
/// Pure and local. NDCG is computed only from graded relevance
/// labels the caller supplies (local history / test fixtures) —
/// this file invents no metric and claims no quality number of
/// its own. Diversity re-ranking (MMR over genre sets) runs after
/// the taste scorer, so it can only reorder picks the scorer
/// already gated; it never admits a new candidate. Cold start
/// stays honest, matching the Because-You doctrine: with too
/// little signal the state is reported as cold/warming and no
/// trending fill-in is fabricated — the only cold-start affinity
/// allowed is genres the user explicitly chose.
library;

import 'dart:math' as math;

import '../models/home_row.dart' show BecauseYouPick;
import '../privacy/adult_genre.dart';

/// DCG@k with graded relevance gain `2^rel - 1` and `log2(i+1)`
/// discount (i 1-based). [rankedRelevance] is the relevance grade
/// of each ranked item in shown order; negative or non-finite
/// grades count as 0, so one corrupt grade cannot poison the
/// metric into NaN/Infinity. k <= 0 or an empty list is 0.
double dcgAtK(List<num> rankedRelevance, int k) {
  if (k <= 0) return 0;
  var sum = 0.0;
  final n = math.min(k, rankedRelevance.length);
  for (var i = 0; i < n; i++) {
    final rel = rankedRelevance[i].toDouble();
    if (!rel.isFinite || rel <= 0) continue;
    sum += (math.pow(2, rel) - 1) / (math.log(i + 2) / math.ln2);
  }
  return sum;
}

/// NDCG@k in [0, 1]: DCG of [rankedRelevance] over the ideal
/// ordering of the same grades. An all-zero (or empty) relevance
/// list has no ideal gain, so NDCG is defined as 0 — never NaN,
/// never a fabricated perfect score.
double ndcgAtK(List<num> rankedRelevance, int k) {
  if (k <= 0 || rankedRelevance.isEmpty) return 0;
  // Sanitise before sorting: NaN sorts above every finite grade, so
  // an unsanitised ideal would rank a corrupt grade first and
  // inflate the score. Non-finite grades are 0, as in [dcgAtK].
  final ideal = [
    for (final grade in rankedRelevance) grade.isFinite ? grade : 0,
  ]..sort((a, b) => b.compareTo(a));
  final idcg = dcgAtK(ideal, k);
  if (idcg <= 0) return 0;
  return dcgAtK(rankedRelevance, k) / idcg;
}

/// Precision@k: fraction of the first k ranked items whose grade
/// is at least [relevantAtLeast]. Denominator is k itself (a
/// short list is not rewarded for showing less). A non-finite
/// threshold or grade is corrupt, never a hit: -Infinity would
/// otherwise fabricate a perfect 1.0 from zero grades, the same
/// poisoning [dcgAtK] guards against.
double precisionAtK(
  List<num> rankedRelevance,
  int k, {
  num relevantAtLeast = 1,
}) {
  if (k <= 0 || !relevantAtLeast.isFinite) return 0;
  var hits = 0;
  final n = math.min(k, rankedRelevance.length);
  for (var i = 0; i < n; i++) {
    final grade = rankedRelevance[i];
    if (grade.isFinite && grade >= relevantAtLeast) hits++;
  }
  return hits / k;
}

/// Intra-list diversity in [0, 1]: mean pairwise genre distance
/// (1 - Jaccard) over [genreSets]. Fewer than two sets, or sets
/// that are all empty, give 0 — no diversity is claimed from no
/// information. One empty vs one non-empty set is distance 1
/// only when the other actually names genres.
double intraListDiversity(List<Set<String>> genreSets) {
  if (genreSets.length < 2) return 0;
  var total = 0.0;
  var pairs = 0;
  for (var i = 0; i < genreSets.length; i++) {
    for (var j = i + 1; j < genreSets.length; j++) {
      total += genreDistance(genreSets[i], genreSets[j]);
      pairs++;
    }
  }
  return pairs == 0 ? 0 : total / pairs;
}

/// 1 - Jaccard similarity of two genre sets (folded comparison).
double genreDistance(Set<String> a, Set<String> b) {
  final fa = {for (final g in a) g.trim().toLowerCase()}..remove('');
  final fb = {for (final g in b) g.trim().toLowerCase()}..remove('');
  if (fa.isEmpty && fb.isEmpty) return 0;
  final union = fa.union(fb).length;
  if (union == 0) return 0;
  return 1 - fa.intersection(fb).length / union;
}

/// MMR diversity re-rank of already-gated [picks]: greedily take
/// the pick maximising `lambda * normalisedScore -
/// (1 - lambda) * maxGenreSimilarityToTaken`. The top pick by
/// score always stays first (nothing taken yet, similarity 0).
/// Deterministic: ties keep the scorer's order. [lambda] is
/// clamped to [0, 1]; lambda 1 returns the input order unchanged.
List<BecauseYouPick> diversifyBecauseYou(
  List<BecauseYouPick> picks, {
  double lambda = 0.8,
}) {
  if (picks.length < 2) return List.unmodifiable(picks);
  final lam = lambda.clamp(0.0, 1.0);
  if (lam >= 1) return List.unmodifiable(picks);
  final maxScore = picks.map((p) => p.score).reduce(math.max);
  double relevance(BecauseYouPick p) =>
      maxScore <= 0 ? 0 : p.score / maxScore;
  Set<String> genresOf(BecauseYouPick p) =>
      p.item.genres.map((g) => g.trim().toLowerCase()).toSet()..remove('');
  final remaining = [...picks];
  final taken = <BecauseYouPick>[];
  final takenGenres = <Set<String>>[];
  while (remaining.isNotEmpty) {
    var bestIndex = 0;
    var bestValue = double.negativeInfinity;
    for (var i = 0; i < remaining.length; i++) {
      final candidate = remaining[i];
      var maxSimilarity = 0.0;
      if (takenGenres.isNotEmpty) {
        final genres = genresOf(candidate);
        for (final takenSet in takenGenres) {
          final similarity = 1 - genreDistance(genres, takenSet);
          // Two genre-less picks are not "similar" — distance 0
          // there means no information, not sameness.
          final effective =
              (genres.isEmpty && takenSet.isEmpty) ? 0.0 : similarity;
          if (effective > maxSimilarity) maxSimilarity = effective;
        }
      }
      final value = lam * relevance(candidate) - (1 - lam) * maxSimilarity;
      if (value > bestValue) {
        bestValue = value;
        bestIndex = i;
      }
    }
    final chosen = remaining.removeAt(bestIndex);
    taken.add(chosen);
    takenGenres.add(genresOf(chosen));
  }
  return List.unmodifiable(taken);
}

/// Cold-start state of the taste signal. [cold]: no usable seed;
/// [warming]: some seed but below the row's minimum; [ready]:
/// enough signal to rank. The row stays absent while cold —
/// this only names the state so UI/copy can be honest about it.
enum RecoColdStart { cold, warming, ready }

/// Assess cold-start from counts the caller already knows.
/// [seedCount] is genre-bearing seeds for the active profile,
/// [pickCount] surviving picks, [minPicks] the row minimum.
RecoColdStart assessColdStart({
  required int seedCount,
  required int pickCount,
  required int minPicks,
}) {
  if (seedCount <= 0) return RecoColdStart.cold;
  if (pickCount < minPicks) return RecoColdStart.warming;
  return RecoColdStart.ready;
}

/// Genre affinity from genres the user EXPLICITLY chose (e.g. an
/// onboarding picker) — the only cold-start signal allowed, since
/// it is stated preference, not inferred or fabricated popularity.
/// Adult genres are dropped when adult is not allowed, duplicates
/// and blanks collapse, and every chosen genre weighs the same:
/// the user ranked nothing, so neither do we.
Map<String, int> explicitGenreAffinity(
  Iterable<String> chosenGenres, {
  required bool adultAllowed,
}) {
  final out = <String, int>{};
  for (final genre in chosenGenres) {
    final trimmed = genre.trim();
    if (trimmed.isEmpty) continue;
    if (!adultAllowed && isAdultGenreName(trimmed)) continue;
    out[trimmed.toLowerCase()] = 1;
  }
  return Map.unmodifiable(out);
}
