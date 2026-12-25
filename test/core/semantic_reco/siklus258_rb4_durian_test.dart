// Siklus258: tanda Batak Mc/Mn tanpa basis dulu lolos
// embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus258 baseless batak marks dropped', () {
    for (var r = 0x1BE6; r <= 0x1BF3; r++) {
      final m = String.fromCharCode(r);
      for (final s in ['${m}abc', 'x ${m}abc', '.${m}abc']) {
        expect(
            SemanticRecoPolicy.embeddingText({'title': s}),
            isNot(contains(RegExp('[\u1BE6-\u1BF3]'))),
            reason: s.runes.toString());
        expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
        expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
      }
    }
  });
  test('siklus258 based batak marks stays exact', () {
    for (final s in [
      '\u1BC0\u1BE6abc',
      '\u1BC0\u1BE7abc',
      '\u1BC0\u1BEAabc',
      '\u1BC0\u1BF0abc',
      '\u1BC0\u1BF3abc',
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
