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

  test("siklus215 padded series shares the plain series cap", () {
    expect(
      ids([c("a", " s1 "), c("b", "s1"), c("c", "s1"), c("d", "s1")]),
      ["a/s1", "b/s1"],
    );
  });

  test("siklus215 blank series is unknown, never beats a known series", () {
    expect(
      ids([c("a", " "), c("b", ""), c("c", "  "), c("d", null)]),
      ["a/null", "b/null", "c/null", "d/null"],
    );
    expect(
      ids([c("a", " "), c("a", "s1"), c("b", "s1"), c("c", "s1")]),
      ["a/s1", "b/s1"],
    );
    expect(
      ids([c("a", "s1"), c("a", " "), c("b", "s1"), c("c", "s1")]),
      ["a/s1", "b/s1"],
    );
  });
}
