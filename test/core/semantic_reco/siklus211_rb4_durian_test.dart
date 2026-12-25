import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  const model = EmbeddingModel(id: 'm1', dimension: 64, version: 1);

  test('siklus211 huge finite vector normalizes instead of overflow null', () {
    final v = SemanticRecoPolicy.normalizeVector(
      List<double>.filled(64, 1e200),
      model,
    );
    expect(v, isNotNull);
    expect(v![0], closeTo(0.125, 1e-12));
    final norm = v.fold<double>(0, (a, c) => a + c * c);
    expect(norm, closeTo(1.0, 1e-9));
  });

  test('siklus211 tiny finite vector normalizes instead of underflow null', () {
    final v = SemanticRecoPolicy.normalizeVector(
      List<double>.filled(64, 1e-200),
      model,
    );
    expect(v, isNotNull);
    expect(v![0], closeTo(0.125, 1e-12));
  });

  test('siklus211 ordinary and invalid vectors unchanged', () {
    final v = SemanticRecoPolicy.normalizeVector(
      List<double>.filled(64, 1.0),
      model,
    );
    expect(v![0], closeTo(0.125, 1e-12));
    expect(
      SemanticRecoPolicy.normalizeVector(List<double>.filled(64, 0), model),
      isNull,
    );
    final nan = List<double>.filled(64, 1.0)..[0] = double.nan;
    expect(SemanticRecoPolicy.normalizeVector(nan, model), isNull);
  });
}
