// Siklus244: combining Telugu/Kannada/Sinhala tanpa basis
// dulu lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus244 baseless telugu kannada sinhala combining dropped', () {
    for (final s in [
      '\u0C3Eabc',
      'x \u0C4Dabc',
      '.\u0C3Cabc',
      '\u0C62abc',
      '\u0CBFabc',
      'x \u0CCDabc',
      '.\u0CBCabc',
      '\u0CE2abc',
      '\u0DD2abc',
      'x \u0DCAabc',
      '.\u0D81abc',
      '\u0DD6abc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0C00\u0C04\u0C3C\u0C3E-\u0C40\u0C46-\u0C48\u0C4A-\u0C4D\u0C55\u0C56\u0C62\u0C63\u0C81\u0CBC\u0CBF\u0CC6\u0CCC\u0CCD\u0CE2\u0CE3\u0D81\u0DCA\u0DD2-\u0DD4\u0DD6]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus244 based telugu kannada sinhala combining stays exact', () {
    for (final s in [
      '\u0C15\u0C3Eabc',
      '\u0C15\u0C4D\u0C15abc',
      '\u0C95\u0CBFabc',
      '\u0C95\u0CCD\u0C95abc',
      '\u0D9A\u0DD2abc',
      '\u0D9A\u0DCA\u0D9Aabc',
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
