// Siklus240: combining Thai/Lao tanpa basis dulu lolos
// embeddingText/isValidUpsertBatch/sanitizeFilters utuh.
// Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus240 baseless thai lao combining dropped rejected', () {
    for (final s in [
      '\u0E31abc',
      'x \u0E34abc',
      '.\u0E47abc',
      '\u0E4Dabc',
      '\u0EB1abc',
      'x \u0EB4abc',
      '\u0EC8abc',
      '\u0ECDabc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0E31\u0E34-\u0E3A\u0E47-\u0E4E\u0EB1\u0EB4-\u0EBC\u0EC8-\u0ECD]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus240 based thai lao combining stays exact', () {
    for (final s in [
      '\u0E01\u0E34abc',
      '\u0E01\u0E31abc',
      '\u0E81\u0EB4abc',
      '\u0E81\u0EC8abc',
      'e\u0301abc',
      'Hello, world!',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}), s,
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isTrue);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), {'genre': s});
    }
  });
}
