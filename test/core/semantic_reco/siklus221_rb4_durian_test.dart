import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  SemanticCandidate c(String id, String? series, double score) =>
      SemanticCandidate(id: id, score: score, seriesId: series);

  test('siklus221 series case variants share one per-series cap', () {
    final out = SemanticRecoPolicy.rerank(
      [
        c('a', 'S1', 0.9),
        c('b', 's1', 0.8),
        c('c', 'S1', 0.7),
        c('d', 's1', 0.6),
        c('e', 's2', 0.5),
      ],
      minScore: 0.35,
    );
    expect(out.map((e) => '${e.id}/${e.seriesId}').toList(),
        ['a/s1', 'b/s1', 'e/s2']);
  });

  test('siklus221 duplicate series casing is deterministic any order', () {
    for (final input in [
      [c('a', 'S1', 0.9), c('a', 's1', 0.9)],
      [c('a', 's1', 0.9), c('a', 'S1', 0.9)],
    ]) {
      final out = SemanticRecoPolicy.rerank(input, minScore: 0.35);
      expect(out.single.seriesId, 's1');
    }
    // Plain lowercase series and unknown series are unchanged.
    final plain = SemanticRecoPolicy.rerank(
      [c('a', 's1', 0.9), c('b', null, 0.8)],
      minScore: 0.35,
    );
    expect(plain.map((e) => e.seriesId).toList(), ['s1', null]);
  });
}
