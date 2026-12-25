import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus231 short lone RI and trailing ZWJ are dropped/rejected', () {
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul \u{1F1EF}'}),
      'Judul '.trimRight(),
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul \u{1F468}\u200D'}),
      'Judul \u{1F468}',
    );
    expect(
      SemanticRecoPolicy.embeddingText({
        'title': '\u{1F1EF}',
        'genres': ['Drama'],
      }),
      'Drama',
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch({'a1': 'Judul \u{1F1EF}'}),
      isFalse,
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch({'a1': 'Judul\u200D \n'}),
      isFalse,
    );
  });

  test('siklus231 whole flag, internal ZWJ and plain text stay exact', () {
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul \u{1F1EF}\u{1F1F5}'}),
      'Judul \u{1F1EF}\u{1F1F5}',
    );
    expect(
      SemanticRecoPolicy.embeddingText({
        'title': 'Keluarga \u{1F468}\u200D\u{1F469}',
      }),
      'Keluarga \u{1F468}\u200D\u{1F469}',
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch({
        'a1': 'Judul \u{1F1EF}\u{1F1F5}',
      }),
      isTrue,
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch({'a1': 'Judul Biasa'}),
      isTrue,
    );
  });
}
