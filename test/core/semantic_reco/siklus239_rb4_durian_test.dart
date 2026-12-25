// Siklus239: combining Devanagari/Bengali tanpa basis dulu
// lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus239 baseless devanagari bengali combining dropped rejected', () {
    for (final s in [
      '\u0901abc',
      'x \u093Cabc',
      '.\u0941abc',
      '\u094Dabc',
      '\u0952abc',
      '\u0981abc',
      'x \u09CDabc',
      '\u09C1abc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0900-\u0902\u093A\u093C\u0941-\u0948\u094D\u0951-\u0957\u0962\u0963\u0981\u09BC\u09C1-\u09C4\u09CD\u09E2\u09E3]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus239 based devanagari bengali combining stays exact', () {
    for (final s in [
      '\u0915\u0941abc',
      '\u09AC\u09C1abc',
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
