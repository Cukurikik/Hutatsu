// Siklus260: tanda Syriac Mn tanpa basis dulu lolos
// embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus260 baseless syriac mn marks dropped', () {
    for (final r in [0x0711, ...Iterable.generate(27, (i) => 0x0730 + i)]) {
      final m = String.fromCharCode(r);
      for (final s in ['${m}abc', 'x ${m}abc', '.${m}abc']) {
        expect(
            SemanticRecoPolicy.embeddingText({'title': s}),
            isNot(contains(RegExp('[\u0711\u0730-\u074A]'))),
            reason: s.runes.toString());
        expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
        expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
      }
    }
  });
  test('siklus260 based syriac marks stays exact', () {
    for (final s in [
      '\u0710\u0711abc',
      '\u0710\u0730abc',
      '\u0710\u074Aabc',
      '\u0710\u0740abc',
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
