import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus219 padded seed ids normalize like series and exclude', () {
    expect(
      SemanticRecoPolicy.validSeedIds([' a ', 'b', 'a', '  ', 'x y']),
      ['a', 'b'],
    );
  });

  test('siklus219 padded candidate ids kept trimmed and excluded plain', () {
    final out = SemanticRecoPolicy.rerank(
      [
        const SemanticCandidate(id: ' a ', score: 0.9),
        const SemanticCandidate(id: 'b', score: 0.8),
        const SemanticCandidate(id: ' c', score: 0.7),
      ],
      minScore: 0.35,
      excludeIds: const {'c'},
    );
    expect(out.map((c) => c.id).toList(), ['a', 'b']);
  });
}
