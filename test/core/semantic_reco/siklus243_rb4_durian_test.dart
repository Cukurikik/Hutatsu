// Siklus243: combining Gurmukhi/Gujarati/Oriya tanpa basis
// dulu lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus243 baseless gurmukhi gujarati oriya combining dropped', () {
    for (final s in [
      '\u0A41abc',
      'x \u0A4Dabc',
      '.\u0A3Cabc',
      '\u0A70abc',
      '\u0AC1abc',
      'x \u0ACDabc',
      '.\u0ABCabc',
      '\u0AE2abc',
      '\u0B3Fabc',
      'x \u0B4Dabc',
      '.\u0B3Cabc',
      '\u0B62abc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0A01\u0A02\u0A3C\u0A41\u0A42\u0A47\u0A48\u0A4B-\u0A4D\u0A51\u0A70\u0A71\u0A75\u0A81\u0A82\u0ABC\u0AC1-\u0AC5\u0AC7\u0AC8\u0ACD\u0AE2\u0AE3\u0AFA-\u0AFF\u0B01\u0B3C\u0B3F\u0B41-\u0B44\u0B4D\u0B55\u0B56\u0B62\u0B63]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus243 based gurmukhi gujarati oriya combining stays exact', () {
    for (final s in [
      '\u0A15\u0A41abc',
      '\u0A15\u0A4D\u0A15abc',
      '\u0A95\u0AC1abc',
      '\u0A95\u0ACD\u0A95abc',
      '\u0B15\u0B3Fabc',
      '\u0B15\u0B4D\u0B15abc',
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
