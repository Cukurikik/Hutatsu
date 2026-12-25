import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/recommendation/reco_quality.dart';

// Siklus205 durian: precisionAtK fabricated a perfect 1.0 when the
// relevance threshold was -Infinity (every zero grade "hit"), and
// counted an infinite grade as a hit — the same corrupt-grade
// poisoning siklus204 removed from DCG/NDCG. A non-finite threshold
// or grade can never be a hit; finite behaviour is unchanged.
void main() {
  test('non-finite threshold never fabricates precision', () {
    expect(
      precisionAtK([0, 0], 2, relevantAtLeast: double.negativeInfinity),
      0,
    );
    expect(precisionAtK([3, 3], 2, relevantAtLeast: double.nan), 0);
    expect(
      precisionAtK([3, 3], 2, relevantAtLeast: double.infinity),
      0,
    );
  });

  test('non-finite grade is never a hit', () {
    expect(precisionAtK([double.infinity, 0], 2), 0);
    expect(precisionAtK([double.nan, 1], 2), 0.5);
  });

  test('finite precision unchanged', () {
    expect(precisionAtK([1, 0, 1], 3), closeTo(2 / 3, 1e-9));
    expect(precisionAtK([2, 1], 2, relevantAtLeast: 2), 0.5);
    expect(precisionAtK([1], 4), 0.25);
  });
}
