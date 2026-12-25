// Siklus251: spacing Mc Tai Tham/Cham/Meetei Mayek tanpa
// basis dulu lolos embeddingText/isValidUpsertBatch/
// sanitizeFilters utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus251 baseless tai tham cham meetei spacing dropped', () {
    for (final s in [
      '\u1A55abc',
      'x \u1A57abc',
      '.\u1A61abc',
      '\u1A72abc',
      '\uAA2Fabc',
      'x \uAA33abc',
      '.\uAA4Dabc',
      '\uABE3abc',
      'x \uABE6abc',
      '.\uABEAabc',
      '\uABECabc',
    ]) {
      expect(
          SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp(
              '[\u1A55\u1A57\u1A61\u1A63\u1A64\u1A6D-\u1A72\uAA2F\uAA30\uAA33\uAA34\uAA4D\uABE3\uABE4\uABE6\uABE7\uABE9\uABEA\uABEC]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus251 based tai tham cham meetei spacing stays exact', () {
    for (final s in [
      '\u1A20\u1A55abc',
      '\u1A20\u1A72abc',
      '\uAA00\uAA2Fabc',
      '\uAA00\uAA4Dabc',
      '\uABC0\uABE3abc',
      '\uABC0\uABECabc',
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
