import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus232 lone RI and dangling ZWJ anywhere dropped/rejected', () {
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul \u{1F1EF} Tengah'}),
      'Judul  Tengah',
    );
    expect(
      SemanticRecoPolicy.embeddingText({
        'title': 'Judul \u{1F1EF}\u{1F1F5}\u{1F1EF} Tengah',
      }),
      'Judul \u{1F1EF}\u{1F1F5} Tengah',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': '\u200DJudul'}),
      'Judul',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul \u200D Tengah'}),
      'Judul  Tengah',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul\u200D Tengah'}),
      'Judul Tengah',
    );
    for (final corrupt in <String>[
      'Judul \u{1F1EF} Tengah',
      'Judul \u{1F1EF}\u{1F1F5}\u{1F1EF} Tengah',
      '\u200DJudul',
      'Judul \u200D Tengah',
      'Judul\u200D Tengah',
    ]) {
      expect(
        SemanticRecoPolicy.isValidUpsertBatch({'a1': corrupt}),
        isFalse,
        reason: corrupt,
      );
    }
    expect(
      SemanticRecoPolicy.sanitizeFilters({'genre': 'Drama \u{1F1EF}'}),
      isEmpty,
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'genre': 'Drama\u200D'}),
      isEmpty,
    );
  });

  test('siklus232 whole flag and internal ZWJ stay exact everywhere', () {
    expect(
      SemanticRecoPolicy.embeddingText({
        'title': 'Judul \u{1F1EF}\u{1F1F5} Tengah',
      }),
      'Judul \u{1F1EF}\u{1F1F5} Tengah',
    );
    expect(
      SemanticRecoPolicy.embeddingText({
        'title': 'Keluarga \u{1F468}\u200D\u{1F469} Tengah',
      }),
      'Keluarga \u{1F468}\u200D\u{1F469} Tengah',
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch({
        'a1': 'Judul \u{1F1EF}\u{1F1F5} Tengah',
      }),
      isTrue,
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'genre': 'Drama'}),
      {'genre': 'Drama'},
    );
  });
}
