import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/semantic_reco/semantic_recommendation.dart";

void main() {
  SemanticCandidate c(String id, String? series) => SemanticCandidate(
        id: id,
        score: 0.8,
        popularity: 5,
        seriesId: series,
      );
  List<String> ids(List<SemanticCandidate> l) =>
      SemanticRecoPolicy.rerank(l, minScore: 0.35)
          .map((e) => "${e.id}/${e.seriesId}")
          .toList();

  test("siklus214 full tie duplicate keeps smallest series any order", () {
    final expected = ["a/s1", "b/s1"];
    expect(ids([c("a", "s2"), c("a", "s1"), c("b", "s1"), c("c", "s1")]),
        expected);
    expect(ids([c("a", "s1"), c("a", "s2"), c("b", "s1"), c("c", "s1")]),
        expected);
  });

  test("siklus214 full tie known series wins over null any order", () {
    final expected = ["a/s1", "b/s1"];
    expect(ids([c("a", null), c("a", "s1"), c("b", "s1"), c("c", "s1")]),
        expected);
    expect(ids([c("a", "s1"), c("a", null), c("b", "s1"), c("c", "s1")]),
        expected);
  });
}
