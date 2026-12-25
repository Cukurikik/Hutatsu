import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  SemanticCandidate c(String id, String? series, double score) =>
      SemanticCandidate(id: id, score: score, seriesId: series);

  test('siklus216 invalid series is unknown, never capped as a series', () {
    final out = SemanticRecoPolicy.rerank(
      [
        c('a', 's 1', 0.9),
        c('b', 's 1', 0.8),
        c('c', 's 1', 0.7),
        c('d', 'https://x.example/u1', 0.6),
      ],
      minScore: 0.35,
    );
    expect(out.map((e) => e.id), ['a', 'b', 'c', 'd']);
    expect(out.map((e) => e.seriesId), [null, null, null, null]);
  });

  test('siklus216 invalid series never beats a known series on a tie', () {
    for (final input in [
      [c('a', 's 1', 0.9), c('a', 's1', 0.9)],
      [c('a', 's1', 0.9), c('a', 's 1', 0.9)],
    ]) {
      final out = SemanticRecoPolicy.rerank(input, minScore: 0.35);
      expect(out.single.seriesId, 's1');
    }
    // A valid series is unchanged, cap included.
    final capped = SemanticRecoPolicy.rerank(
      [c('a', 's1', 0.9), c('b', 's1', 0.8), c('c', 's1', 0.7)],
      minScore: 0.35,
    );
    expect(capped.map((e) => e.id), ['a', 'b']);
  });
}
