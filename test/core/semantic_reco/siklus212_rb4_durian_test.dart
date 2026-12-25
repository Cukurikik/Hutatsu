import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/semantic_reco/semantic_recommendation.dart";

void main() {
  test("siklus212 huge finite vectors keep their cosine", () {
    expect(
      SemanticRecoPolicy.cosine(
        const <double>[1e200, 1e200],
        const <double>[1e200, 1e200],
      ),
      closeTo(1, 1e-12),
    );
    expect(
      SemanticRecoPolicy.cosine(
        const <double>[1e200, 1e200],
        const <double>[-1e200, -1e200],
      ),
      closeTo(-1, 1e-12),
    );
  });

  test("siklus212 tiny finite vectors keep their cosine", () {
    expect(
      SemanticRecoPolicy.cosine(
        const <double>[1e-200, 1e-200],
        const <double>[1e-200, 1e-200],
      ),
      closeTo(1, 1e-12),
    );
  });

  test("siklus212 ordinary and invalid vectors unchanged", () {
    expect(
      SemanticRecoPolicy.cosine(const <double>[1, 0], const <double>[1, 0]),
      1,
    );
    expect(
      SemanticRecoPolicy.cosine(const <double>[1, 0], const <double>[0, 1]),
      0,
    );
    expect(
      SemanticRecoPolicy.cosine(const <double>[0, 0], const <double>[1, 0]),
      0,
    );
    expect(
      SemanticRecoPolicy.cosine(
        const <double>[double.nan, 0],
        const <double>[1, 0],
      ),
      isNull,
    );
    expect(
      SemanticRecoPolicy.cosine(const <double>[1], const <double>[1, 0]),
      isNull,
    );
  });
}
