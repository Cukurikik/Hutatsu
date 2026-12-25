import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  const model = EmbeddingModel(id: 'model-x', dimension: 64, version: 1);

  SemanticPlan planFor(double minScore) => SemanticRecoPolicy.plan(
        approvedModels: const [model],
        modelId: 'model-x',
        seedKind: SemanticSeedKind.similarToTitle,
        seedIds: const ['abc'],
        incognito: false,
        personalOptIn: false,
        signedIn: false,
        minScore: minScore,
      );

  test('plan does not launder -Infinity minScore into a zero threshold', () {
    final plan = planFor(double.negativeInfinity);
    expect(plan.minScore.isFinite, isFalse);
    expect(
      SemanticRecoPolicy.rerank(
        const [SemanticCandidate(id: 'mid', score: 0.1)],
        minScore: plan.minScore,
      ),
      isEmpty,
    );
  });

  test('plan does not fabricate a threshold from NaN or +Infinity', () {
    expect(planFor(double.nan).minScore.isNaN, isTrue);
    expect(planFor(double.infinity).minScore, double.infinity);
  });

  test('finite minScore is clamped exactly as before', () {
    expect(planFor(-0.5).minScore, 0.0);
    expect(planFor(0.35).minScore, 0.35);
    expect(planFor(2.0).minScore, 1.0);
  });
}
