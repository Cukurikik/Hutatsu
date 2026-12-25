// Siklus249: spacing Mc Tibetan/Limbu/Lepcha tanpa basis dulu
// lolos embeddingText/isValidUpsertBatch/sanitizeFilters utuh.
// Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus249 baseless tibetan limbu lepcha spacing dropped', () {
    for (final s in [
      '\u0F3Eabc',
      'x \u0F3Fabc',
      '.\u0F7Fabc',
      '\u1923abc',
      'x \u1929abc',
      '.\u1930abc',
      '\u1938abc',
      '\u1C24abc',
      'x \u1C2Babc',
      '.\u1C34abc',
      '\u1C35abc',
    ]) {
      expect(
          SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp(
              '[\u0F3E\u0F3F\u0F7F\u1923-\u1926\u1929-\u192B\u1930\u1931\u1933-\u1938\u1C24-\u1C2B\u1C34\u1C35]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus249 based tibetan limbu lepcha spacing stays exact', () {
    for (final s in [
      '\u0F40\u0F3Eabc',
      '\u0F40\u0F7Fabc',
      '\u1901\u1923abc',
      '\u1901\u1938abc',
      '\u1C00\u1C24abc',
      '\u1C00\u1C35abc',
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
