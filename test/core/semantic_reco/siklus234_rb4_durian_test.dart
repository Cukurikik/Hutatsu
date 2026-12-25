// Siklus234: skin-tone modifier tanpa basis (awal/antar-spasi/run)
// dulu lolos embeddingText/isValidUpsertBatch/sanitizeFilters utuh,
// sama korupnya mark/selector tanpa basis siklus233. Modifier pada
// emoji sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus234 baseless skin-tone modifier dropped/rejected', () {
    expect(
      SemanticRecoPolicy.embeddingText({'title': '\u{1F3FD}Hero'}),
      'Hero',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Hero \u{1F3FD}Academy'}),
      'Hero Academy',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': '\u{1F3FB}\u{1F3FF}Hero'}),
      'Hero',
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch({'id1': '\u{1F3FD}Hero'}),
      isFalse,
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch({'id1': 'Hero \u{1F3FB}Academy'}),
      isFalse,
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'genre': '\u{1F3FD}Action'}),
      isEmpty,
    );
  });

  test('siklus234 modifier on emoji stays exact everywhere', () {
    const wave = 'Wave \u{1F44B}\u{1F3FD} Hero';
    expect(SemanticRecoPolicy.embeddingText({'title': wave}), wave);
    expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': wave}), isTrue);
    expect(
      SemanticRecoPolicy.sanitizeFilters({'genre': 'Action \u{1F44B}\u{1F3FF}'}),
      {'genre': 'Action \u{1F44B}\u{1F3FF}'},
    );
  });
}
