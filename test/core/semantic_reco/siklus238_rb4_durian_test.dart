// Siklus238: combining Hebrew/Arabic tanpa basis dulu lolos
// embeddingText/isValidUpsertBatch/sanitizeFilters utuh.
// Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus238 baseless hebrew arabic combining dropped rejected', () {
    for (final s in [
      '\u05B0abc',
      'x \u05B1abc',
      '.\u05BDabc',
      '\u064Babc',
      'x \u0652abc',
      '\u0670abc',
      '\u06D6abc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0591-\u05C7\u064B-\u065F\u0670\u06D6]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus238 based hebrew arabic combining stays exact', () {
    for (final s in [
      '\u05D0\u05B0abc',
      '\u0628\u064Babc',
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
