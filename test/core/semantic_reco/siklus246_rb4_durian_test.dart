// Siklus246: spacing Mc Devanagari/Bengali/Tamil tanpa basis
// dulu lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus246 baseless devanagari bengali tamil spacing dropped', () {
    for (final s in [
      '\u0903abc',
      'x \u093Eabc',
      '.\u093Fabc',
      '\u094Babc',
      '\u094Eabc',
      '\u0982abc',
      'x \u09BEabc',
      '.\u09C7abc',
      '\u09D7abc',
      '\u0BBEabc',
      'x \u0BC1abc',
      '.\u0BC6abc',
      '\u0BD7abc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0903\u093B\u093E-\u0940\u0949-\u094C\u094E\u094F\u0982\u0983\u09BE-\u09C0\u09C7\u09C8\u09CB\u09CC\u09D7\u0BBE\u0BBF\u0BC1\u0BC2\u0BC6-\u0BC8\u0BCA-\u0BCC\u0BD7]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus246 based devanagari bengali tamil spacing stays exact', () {
    for (final s in [
      '\u0915\u093Eabc',
      '\u0915\u0903abc',
      '\u09AE\u09BEabc',
      '\u09AE\u09C7abc',
      '\u0B95\u0BBEabc',
      '\u0B95\u0BC1abc',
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
