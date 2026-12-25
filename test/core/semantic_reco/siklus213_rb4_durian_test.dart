import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/semantic_reco/semantic_recommendation.dart";

void main() {
  SemanticCandidate c(String id, double score, int popularity) =>
      SemanticCandidate(id: id, score: score, popularity: popularity);

  test("siklus213 duplicate score tie keeps higher popularity any order", () {
    for (final input in <List<SemanticCandidate>>[
      <SemanticCandidate>[c('a', 0.8, 1), c('a', 0.8, 9), c('b', 0.8, 5)],
      <SemanticCandidate>[c('a', 0.8, 9), c('a', 0.8, 1), c('b', 0.8, 5)],
    ]) {
      final out = SemanticRecoPolicy.rerank(input, minScore: 0.35);
      expect(out.map((e) => e.id), <String>['a', 'b']);
      expect(out.first.popularity, 9);
    }
  });

  test("siklus213 higher score still wins regardless of popularity", () {
    final out = SemanticRecoPolicy.rerank(
      <SemanticCandidate>[c('a', 0.9, 1), c('a', 0.8, 99), c('b', 0.85, 50)],
      minScore: 0.35,
    );
    expect(out.map((e) => e.id), <String>['a', 'b']);
    expect(out.first.score, 0.9);
    expect(out.first.popularity, 1);
  });
}
