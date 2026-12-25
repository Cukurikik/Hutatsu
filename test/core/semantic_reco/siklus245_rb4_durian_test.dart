// Siklus245: spacing Mc Telugu/Kannada/Sinhala tanpa basis
// dulu lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus245 baseless telugu kannada sinhala spacing dropped', () {
    for (final s in [
      '\u0C01abc',
      'x \u0C41abc',
      '.\u0C03abc',
      '\u0C44abc',
      '\u0CBEabc',
      'x \u0CC1abc',
      '.\u0C82abc',
      '\u0CF3abc',
      '\u0CD5abc',
      '\u0DCFabc',
      'x \u0DD9abc',
      '.\u0D82abc',
      '\u0DDFabc',
      '\u0DF2abc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0C01-\u0C03\u0C41-\u0C44\u0C82\u0C83\u0CBE\u0CC0-\u0CC4\u0CC7\u0CC8\u0CCA\u0CCB\u0CD5\u0CD6\u0CF3\u0D82\u0D83\u0DCF-\u0DD1\u0DD8-\u0DDF\u0DF2\u0DF3]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus245 based telugu kannada sinhala spacing stays exact', () {
    for (final s in [
      '\u0C15\u0C41abc',
      '\u0C15\u0C02abc',
      '\u0C95\u0CBEabc',
      '\u0C95\u0CC1abc',
      '\u0D9A\u0DCFabc',
      '\u0D9A\u0DD9abc',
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
