import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  const model = EmbeddingModel(id: 'embed-x', dimension: 64, version: 1);

  SemanticPlan plan({
    List<EmbeddingModel> models = const <EmbeddingModel>[model],
    String modelId = 'embed-x',
    SemanticSeedKind kind = SemanticSeedKind.similarToTitle,
    List<String> seeds = const <String>['title-1'],
    bool incognito = false,
    bool optIn = false,
    bool signedIn = false,
    int used = 0,
    int topK = SemanticRecoPolicy.defaultTopK,
    double minScore = SemanticRecoPolicy.defaultMinScore,
    Map<String, Object> filters = const <String, Object>{},
  }) {
    return SemanticRecoPolicy.plan(
      approvedModels: models,
      modelId: modelId,
      seedKind: kind,
      seedIds: seeds,
      incognito: incognito,
      personalOptIn: optIn,
      signedIn: signedIn,
      queriesUsedToday: used,
      topK: topK,
      minScore: minScore,
      filters: filters,
    );
  }

  group('model gate', () {
    test('no approved model blocks everything with fallback', () {
      final p = plan(models: const <EmbeddingModel>[]);
      expect(p.block, SemanticBlock.modelNotApproved);
      expect(p.mayRun, isFalse);
      expect(p.useNonSemanticFallback, isTrue);
      expect(p.namespace, isNull);
    });

    test('unregistered or unusable model blocks', () {
      expect(plan(modelId: 'other').block, SemanticBlock.modelNotApproved);
      const bad = EmbeddingModel(id: 'Bad Id!', dimension: 64, version: 1);
      expect(
        plan(models: const <EmbeddingModel>[bad], modelId: 'Bad Id!').block,
        SemanticBlock.modelNotApproved,
      );
      const tiny = EmbeddingModel(id: 'tiny', dimension: 8, version: 1);
      expect(
        plan(models: const <EmbeddingModel>[tiny], modelId: 'tiny').block,
        SemanticBlock.modelNotApproved,
      );
    });

    test('namespace is catalog-wide per model generation, no user id', () {
      final p = plan();
      expect(p.mayRun, isTrue);
      expect(p.namespace, 'catalog-embed-x-v1-d64');
      expect(p.includeValues, isFalse);
    });
  });

  group('privacy gates', () {
    test('incognito blocks even similar-to-title', () {
      expect(plan(incognito: true).block, SemanticBlock.incognito);
    });

    test('personal seeds need opt-in then signed-in account', () {
      expect(
        plan(kind: SemanticSeedKind.personal).block,
        SemanticBlock.consentMissing,
      );
      expect(
        plan(kind: SemanticSeedKind.personal, optIn: true).block,
        SemanticBlock.signedOut,
      );
      expect(
        plan(kind: SemanticSeedKind.personal, optIn: true, signedIn: true)
            .mayRun,
        isTrue,
      );
    });

    test('similar-to-title needs neither opt-in nor account', () {
      expect(plan().mayRun, isTrue);
    });

    test('empty or invalid seeds block; duplicates collapse', () {
      expect(plan(seeds: const <String>[]).block, SemanticBlock.emptySeed);
      expect(
        plan(seeds: const <String>['bad id!', '']).block,
        SemanticBlock.emptySeed,
      );
      expect(
        SemanticRecoPolicy.validSeedIds(
          const <String>['a', 'a', 'b', 'bad id'],
        ),
        <String>['a', 'b'],
      );
    });

    test('daily budget blocks at the cap', () {
      expect(
        plan(used: SemanticRecoPolicy.maxQueriesPerDay).block,
        SemanticBlock.budgetExhausted,
      );
      expect(
        plan(used: SemanticRecoPolicy.maxQueriesPerDay - 1).mayRun,
        isTrue,
      );
    });
  });

  group('query shaping', () {
    test('topK and minScore are clamped', () {
      final p = plan(topK: 9999, minScore: 2);
      expect(p.topK, SemanticRecoPolicy.maxTopK);
      expect(p.minScore, 1.0);
      expect(plan(topK: 0).topK, 1);
    });

    test('filters are allowlisted; age/rating keys dropped', () {
      final p = plan(
        filters: const <String, Object>{
          'mediaType': 'anime',
          'ageRating': '18+',
          'rating': 4,
          'yearFrom': 2020,
          'yearTo': 2010,
          'genre': '  action  ',
          'language': '',
        },
      );
      expect(p.filters, <String, Object>{
        'mediaType': 'anime',
        'genre': 'action',
      });
    });
  });

  group('vectors', () {
    test('normalize rejects wrong dimension, non-finite, zero norm', () {
      expect(
        SemanticRecoPolicy.normalizeVector(List<double>.filled(63, 1), model),
        isNull,
      );
      final nan = List<double>.filled(64, 1)..[0] = double.nan;
      expect(SemanticRecoPolicy.normalizeVector(nan, model), isNull);
      final inf = List<double>.filled(64, 1)..[0] = double.infinity;
      expect(SemanticRecoPolicy.normalizeVector(inf, model), isNull);
      expect(
        SemanticRecoPolicy.normalizeVector(List<double>.filled(64, 0), model),
        isNull,
      );
    });

    test('normalize produces unit norm; cosine is exact', () {
      final v = SemanticRecoPolicy.normalizeVector(
        List<double>.filled(64, 1),
        model,
      )!;
      expect(SemanticRecoPolicy.cosine(v, v), closeTo(1, 1e-9));
      expect(SemanticRecoPolicy.cosine(v, const <double>[1]), isNull);
      expect(
        SemanticRecoPolicy.cosine(const <double>[], const <double>[]),
        isNull,
      );
    });
  });

  group('embedding text', () {
    test('only catalog fields are embedded; user fields ignored', () {
      final text = SemanticRecoPolicy.embeddingText(
        const <String, Object?>{
          'title': 'Judul',
          'genres': <String>['action', 'drama'],
          'synopsis': 'Cerita https://spam.example/x hubungi a@b.example',
          'review': 'ulasan pengguna rahasia',
          'history': 'riwayat tontonan',
          'query': 'pencarian pengguna',
        },
      );
      expect(text, contains('Judul'));
      expect(text, contains('action'));
      expect(text, isNot(contains('ulasan pengguna')));
      expect(text, isNot(contains('riwayat')));
      expect(text, isNot(contains('pencarian pengguna')));
      expect(text, isNot(contains('spam.example')));
      expect(text, isNot(contains('a@b.example')));
    });

    test('synopsis and total length are capped; empty stays empty', () {
      final text = SemanticRecoPolicy.embeddingText(
        <String, Object?>{'synopsis': 'x' * 9000},
      );
      expect(text.length, SemanticRecoPolicy.maxSynopsisChars);
      expect(
        SemanticRecoPolicy.embeddingText(
          const <String, Object?>{'review': 'x'},
        ),
        isEmpty,
      );
    });

    test('upsert batch is bounded and all-or-nothing', () {
      expect(
        SemanticRecoPolicy.isValidUpsertBatch(
          const <String, String>{'a': 'teks'},
        ),
        isTrue,
      );
      expect(
        SemanticRecoPolicy.isValidUpsertBatch(
          const <String, String>{'bad id': 'teks'},
        ),
        isFalse,
      );
      expect(
        SemanticRecoPolicy.isValidUpsertBatch(
          const <String, String>{'a': '  '},
        ),
        isFalse,
      );
      expect(
        SemanticRecoPolicy.isValidUpsertBatch(<String, String>{
          for (var i = 0; i <= SemanticRecoPolicy.maxUpsertBatch; i++)
            'id$i': 'teks',
        }),
        isFalse,
      );
    });
  });

  group('rerank', () {
    SemanticCandidate c(
      String id,
      double score, {
      int popularity = 0,
      String? seriesId,
    }) {
      return SemanticCandidate(
        id: id,
        score: score,
        popularity: popularity,
        seriesId: seriesId,
      );
    }

    test('threshold, exclusions and dedupe keep best score', () {
      final out = SemanticRecoPolicy.rerank(
        <SemanticCandidate>[
          c('a', 0.9),
          c('a', 0.95),
          c('seed', 0.99),
          c('low', 0.1),
          c('bad id', 0.99),
          c('nan', double.nan),
        ],
        minScore: 0.35,
        excludeIds: const <String>{'seed'},
      );
      expect(out.map((e) => e.id), <String>['a']);
      expect(out.single.score, 0.95);
    });

    test('deterministic order: score, popularity, id', () {
      final out = SemanticRecoPolicy.rerank(
        <SemanticCandidate>[
          c('b', 0.8, popularity: 5),
          c('a', 0.8, popularity: 5),
          c('c', 0.8, popularity: 9),
          c('d', 0.9),
        ],
        minScore: 0.35,
      );
      expect(out.map((e) => e.id), <String>['d', 'c', 'a', 'b']);
    });

    test('one series cannot flood the rail; topK caps', () {
      final out = SemanticRecoPolicy.rerank(
        <SemanticCandidate>[
          c('s1', 0.99, seriesId: 'franchise'),
          c('s2', 0.98, seriesId: 'franchise'),
          c('s3', 0.97, seriesId: 'franchise'),
          c('other', 0.5),
        ],
        minScore: 0.35,
      );
      expect(out.map((e) => e.id), <String>['s1', 's2', 'other']);
      expect(
        SemanticRecoPolicy.rerank(
          <SemanticCandidate>[c('a', 0.9), c('b', 0.8)],
          minScore: 0.35,
          topK: 1,
        ).length,
        1,
      );
    });
  });

  test('seed count bucket never exposes raw seeds', () {
    expect(SemanticRecoPolicy.seedCountBucket(0), '0');
    expect(SemanticRecoPolicy.seedCountBucket(1), '1');
    expect(SemanticRecoPolicy.seedCountBucket(3), '2-5');
    expect(SemanticRecoPolicy.seedCountBucket(99), '>20');
  });
}
