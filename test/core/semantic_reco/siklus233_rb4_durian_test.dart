import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus233 baseless mark and selector dropped/rejected', () {
    expect(
      SemanticRecoPolicy.embeddingText({'title': '\u0301Judul'}),
      'Judul',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul \u0301Tengah'}),
      'Judul Tengah',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul \u0301\u0300Tengah'}),
      'Judul Tengah',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': '\u20E3Judul'}),
      'Judul',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': '\uFE0FJudul'}),
      'Judul',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul \uFE00Tengah'}),
      'Judul Tengah',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': '\u{E0100}Judul'}),
      'Judul',
    );
    for (final corrupt in <String>[
      '\u0301Judul',
      'Judul \u0301Tengah',
      'Judul \u0301\u0300Tengah',
      '\u20E3Judul',
      '\uFE0FJudul',
      'Judul \uFE00Tengah',
      '\u{E0100}Judul',
    ]) {
      expect(
        SemanticRecoPolicy.isValidUpsertBatch({'a1': corrupt}),
        isFalse,
        reason: corrupt,
      );
    }
    expect(
      SemanticRecoPolicy.sanitizeFilters({'genre': '\u0301Drama'}),
      isEmpty,
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'genre': 'Drama \uFE0F'}),
      isEmpty,
    );
  });

  test('siklus233 based mark and selector stay exact everywhere', () {
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Cafe\u0301 Tengah'}),
      'Cafe\u0301 Tengah',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul \u2764\uFE0F Tengah'}),
      'Judul \u2764\uFE0F Tengah',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul 1\u20E3 Tengah'}),
      'Judul 1\u20E3 Tengah',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul\u{E0100} Tengah'}),
      'Judul\u{E0100} Tengah',
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch({'a1': 'Cafe\u0301 \u2764\uFE0F'}),
      isTrue,
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'genre': 'Cafe\u0301'}),
      {'genre': 'Cafe\u0301'},
    );
  });
}
