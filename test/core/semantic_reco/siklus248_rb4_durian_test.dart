// Siklus248: spacing Mc Malayalam/Myanmar/Khmer tanpa basis
// dulu lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus248 baseless malayalam myanmar khmer spacing dropped', () {
    for (final s in [
      '\u0D02abc',
      'x \u0D3Eabc',
      '.\u0D46abc',
      '\u0D57abc',
      '\u102Babc',
      'x \u1031abc',
      '.\u103Babc',
      '\u109Cabc',
      '\u17B6abc',
      'x \u17BEabc',
      '.\u17C1abc',
      '\u17C8abc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0D02\u0D03\u0D3E-\u0D40\u0D46-\u0D48\u0D4A-\u0D4C\u0D57\u102B\u102C\u1031\u1038\u103B\u103C\u1056\u1057\u1062-\u1064\u1067-\u106D\u1083\u1084\u1087-\u108C\u108F\u109A-\u109C\u17B6\u17BE-\u17C5\u17C7\u17C8]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus248 based malayalam myanmar khmer spacing stays exact', () {
    for (final s in [
      '\u0D15\u0D3Eabc',
      '\u0D15\u0D02abc',
      '\u1000\u102Babc',
      '\u1000\u1031abc',
      '\u1780\u17B6abc',
      '\u1780\u17C1abc',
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
