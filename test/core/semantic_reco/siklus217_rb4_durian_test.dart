import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus217 padded exclude ids still exclude seed and owned', () {
    final out = SemanticRecoPolicy.rerank(
      const [
        SemanticCandidate(id: 'a', score: 0.9),
        SemanticCandidate(id: 'b', score: 0.8),
        SemanticCandidate(id: 'c', score: 0.7),
        SemanticCandidate(id: 'd', score: 0.6),
      ],
      minScore: 0.35,
      excludeIds: const {' a ', 'b', ' c'},
    );
    expect(out.map((e) => e.id).toList(), ['d']);
  });

  test('siklus217 plain and invalid exclude ids unchanged', () {
    final out = SemanticRecoPolicy.rerank(
      const [
        SemanticCandidate(id: 'a', score: 0.9),
        SemanticCandidate(id: 'b', score: 0.8),
      ],
      minScore: 0.35,
      excludeIds: const {'a', '  ', 'x/y'},
    );
    expect(out.map((e) => e.id).toList(), ['b']);
  });
}
