// Siklus237: combining Cyrillic titlo + musical tanpa basis
// dulu lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus237 baseless script combining dropped rejected', () {
    for (final s in [
      '\u2DE0abc',
      'x \u2DFFabc',
      '.\u2DE0abc',
      '\u{1D165}abc',
      'x \u{1D17B}abc',
      '\u{1D16D}abc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u2DE0-\u2DFF]|\u{1D165}|\u{1D16D}|\u{1D17B}'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus237 based script combining stays exact', () {
    for (final s in [
      '\u0410\u2DE0abc',
      '\u{1D15D}\u{1D165}abc',
      '\u{1D15D}\u{1D17B}abc',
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
