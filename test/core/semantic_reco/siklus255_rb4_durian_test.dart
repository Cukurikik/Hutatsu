// Siklus255: Mn Tai Tham tanpa basis dulu lolos
// embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus255 baseless tai tham marks dropped', () {
    for (final s in [
      '\u1A56abc',
      'x \u1A58abc',
      '.\u1A59abc',
      '\u1A5Aabc',
      'x \u1A5Babc',
      '.\u1A5Cabc',
      '\u1A5Dabc',
      'x \u1A5Eabc',
      '.\u1A60abc',
      '\u1A62abc',
      'x \u1A65abc',
      '.\u1A66abc',
      '\u1A67abc',
      'x \u1A68abc',
      '.\u1A69abc',
      '\u1A6Aabc',
      'x \u1A6Babc',
      '.\u1A6Cabc',
      '\u1A73abc',
      'x \u1A74abc',
      '.\u1A75abc',
      '\u1A76abc',
      'x \u1A77abc',
      '.\u1A78abc',
      '\u1A79abc',
      'x \u1A7Aabc',
      '.\u1A7Babc',
      '\u1A7Cabc',
      'x \u1A7Fabc',
    ]) {
      expect(
          SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp(
              '[\u1A56\u1A58-\u1A5E\u1A60\u1A62\u1A65-\u1A6C\u1A73-\u1A7C\u1A7F]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus255 based tai tham marks stays exact', () {
    for (final s in [
      '\u1A20\u1A56abc',
      '\u1A20\u1A5Eabc',
      '\u1A20\u1A6Cabc',
      '\u1A20\u1A7Cabc',
      '\u1A20\u1A7Fabc',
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
