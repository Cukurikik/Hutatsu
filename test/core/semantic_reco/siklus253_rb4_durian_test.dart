// Siklus253: Mc/Mn Filipina Tagalog/Hanunoo/Buhid/
// Tagbanwa tanpa basis dulu lolos embeddingText/
// isValidUpsertBatch/sanitizeFilters utuh. Tanpa basis
// korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus253 baseless philippine marks dropped', () {
    for (final s in [
      '\u1712abc',
      'x \u1713abc',
      '.\u1714abc',
      '\u1715abc',
      '\u1732abc',
      'x \u1733abc',
      '.\u1734abc',
      '\u1752abc',
      'x \u1753abc',
      '.\u1772abc',
      '\u1773abc',
    ]) {
      expect(
          SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp(
              '[\u1712-\u1715\u1732-\u1734\u1752\u1753\u1772\u1773]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus253 based philippine marks stays exact', () {
    for (final s in [
      '\u1700\u1712abc',
      '\u1700\u1715abc',
      '\u1720\u1732abc',
      '\u1720\u1734abc',
      '\u1740\u1752abc',
      '\u1760\u1773abc',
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
