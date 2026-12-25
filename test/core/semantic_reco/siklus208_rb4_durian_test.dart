import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  const model = EmbeddingModel(id: 'model-x', dimension: 64, version: 1);

  SemanticPlan planFor(int queriesUsedToday) => SemanticRecoPolicy.plan(
        approvedModels: const [model],
        modelId: 'model-x',
        seedKind: SemanticSeedKind.similarToTitle,
        seedIds: const ['abc'],
        incognito: false,
        personalOptIn: false,
        signedIn: false,
        queriesUsedToday: queriesUsedToday,
      );

  test('negative query counter fails closed instead of bypassing budget', () {
    expect(planFor(-1).block, SemanticBlock.budgetExhausted);
    expect(planFor(-1000000).block, SemanticBlock.budgetExhausted);
    expect(planFor(-1).mayRun, isFalse);
  });

  test('non-negative query counter is unchanged', () {
    expect(planFor(0).block, SemanticBlock.none);
    expect(planFor(199).block, SemanticBlock.none);
    expect(planFor(200).block, SemanticBlock.budgetExhausted);
  });
}
