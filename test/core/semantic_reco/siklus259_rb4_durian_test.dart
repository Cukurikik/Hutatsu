// Siklus259: tanda Lepcha Mn tanpa basis dulu lolos
// embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus259 baseless lepcha mn marks dropped', () {
    for (final r in [...Iterable.generate(8, (i) => 0x1C2C + i), 0x1C36, 0x1C37]) {
      final m = String.fromCharCode(r);
      for (final s in ['${m}abc', 'x ${m}abc', '.${m}abc']) {
        expect(
            SemanticRecoPolicy.embeddingText({'title': s}),
            isNot(contains(RegExp('[\u1C2C-\u1C33\u1C36\u1C37]'))),
            reason: s.runes.toString());
        expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
        expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
      }
    }
  });
  test('siklus259 based lepcha marks stays exact', () {
    for (final s in [
      '\u1C00\u1C2Cabc',
      '\u1C00\u1C2Dabc',
      '\u1C00\u1C33abc',
      '\u1C00\u1C36abc',
      '\u1C00\u1C37abc',
      '\u1C00\u1C24abc',
      '\u1C00\u1C34abc',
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
