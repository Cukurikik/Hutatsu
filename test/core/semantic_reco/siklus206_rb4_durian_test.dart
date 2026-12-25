import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  final candidates = <SemanticCandidate>[
    SemanticCandidate(id: 'low', score: -0.9),
    SemanticCandidate(id: 'mid', score: 0.1),
    SemanticCandidate(id: 'high', score: 0.9),
  ];

  test('NaN minScore admits nothing instead of everything', () {
    expect(
      SemanticRecoPolicy.rerank(candidates, minScore: double.nan),
      isEmpty,
    );
  });

  test('infinite minScore admits nothing', () {
    expect(
      SemanticRecoPolicy.rerank(
        candidates,
        minScore: double.negativeInfinity,
      ),
      isEmpty,
    );
    expect(
      SemanticRecoPolicy.rerank(candidates, minScore: double.infinity),
      isEmpty,
    );
  });

  test('finite minScore is unchanged', () {
    expect(
      SemanticRecoPolicy.rerank(candidates, minScore: 0.35)
          .map((c) => c.id),
      <String>['high'],
    );
    expect(
      SemanticRecoPolicy.rerank(candidates, minScore: 0)
          .map((c) => c.id),
      <String>['high', 'mid'],
    );
  });
}
