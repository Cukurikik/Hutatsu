import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/recommendation/reco_quality.dart';

// Siklus204 durian: a non-finite relevance grade poisoned the metric —
// dcgAtK([NaN, 1]) was NaN and ndcgAtK([inf, 1]) was NaN, against the
// documented "never NaN" contract. Non-finite grades count as 0, like
// negative grades already did.
void main() {
  final secondRankGain = 1 / (math.log(3) / math.ln2);

  test('NaN grade counts as zero, NDCG stays finite', () {
    expect(dcgAtK([double.nan, 1], 2), closeTo(secondRankGain, 1e-12));
    expect(ndcgAtK([double.nan, 1], 2), closeTo(secondRankGain, 1e-12));
    expect(ndcgAtK([double.nan, double.nan], 2), 0);
  });

  test('infinite grade counts as zero, NDCG stays finite', () {
    expect(
      dcgAtK([double.infinity, 1], 2),
      closeTo(secondRankGain, 1e-12),
    );
    expect(
      ndcgAtK([double.infinity, 1], 2),
      closeTo(secondRankGain, 1e-12),
    );
    expect(dcgAtK([double.negativeInfinity, 1], 2),
        closeTo(secondRankGain, 1e-12));
  });

  test('finite grades are unchanged', () {
    expect(dcgAtK([1], 1), 1);
    expect(ndcgAtK([3, 2, 1], 3), closeTo(1, 1e-12));
    expect(dcgAtK([-5, 1], 2), closeTo(secondRankGain, 1e-12));
    expect(ndcgAtK([0, 0], 2), 0);
  });
}
