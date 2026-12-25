// Siklus247: spacing Mc Gurmukhi/Gujarati/Oriya tanpa basis
// dulu lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus247 baseless gurmukhi gujarati oriya spacing dropped', () {
    for (final s in [
      '\u0A03abc',
      'x \u0A3Eabc',
      '.\u0A3Fabc',
      '\u0A40abc',
      '\u0A83abc',
      'x \u0ABEabc',
      '.\u0AC9abc',
      '\u0ACCabc',
      '\u0B02abc',
      'x \u0B3Eabc',
      '.\u0B47abc',
      '\u0B57abc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0A03\u0A3E-\u0A40\u0A83\u0ABE-\u0AC0\u0AC9\u0ACB\u0ACC\u0B02\u0B03\u0B3E\u0B40\u0B47\u0B48\u0B4B\u0B4C\u0B57]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus247 based gurmukhi gujarati oriya spacing stays exact', () {
    for (final s in [
      '\u0A15\u0A3Eabc',
      '\u0A15\u0A03abc',
      '\u0A97\u0ABEabc',
      '\u0A97\u0AC9abc',
      '\u0B15\u0B3Eabc',
      '\u0B15\u0B47abc',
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
