import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus210: cosine score outside [-1, 1] is dropped fail-closed', () {
    final out = SemanticRecoPolicy.rerank(
      const <SemanticCandidate>[
        SemanticCandidate(id: 'over', score: 2.5),
        SemanticCandidate(id: 'justOver', score: 1.0001),
        SemanticCandidate(id: 'exact', score: 1.0),
        SemanticCandidate(id: 'ok', score: 0.9),
        SemanticCandidate(id: 'under', score: -2.0),
        SemanticCandidate(id: 'exactLow', score: -1.0),
      ],
      minScore: -3,
    );
    expect(out.map((e) => e.id), <String>['exact', 'ok', 'exactLow']);
  });

  test('siklus210: corrupt over-range duplicate cannot shadow valid score',
      () {
    final out = SemanticRecoPolicy.rerank(
      const <SemanticCandidate>[
        SemanticCandidate(id: 'a', score: 2.5),
        SemanticCandidate(id: 'a', score: 0.9),
        SemanticCandidate(id: 'b', score: 0.8),
      ],
      minScore: 0.35,
    );
    expect(out.map((e) => e.id), <String>['a', 'b']);
    expect(out.first.score, 0.9);
  });
}
