// Siklus256: Mn Balinese tanpa basis dulu lolos
// embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus256 baseless balinese marks dropped', () {
    for (final s in [
      '\u1B00abc',
      'x \u1B01abc',
      '.\u1B02abc',
      '\u1B03abc',
      'x \u1B34abc',
      '.\u1B36abc',
      '\u1B37abc',
      'x \u1B38abc',
      '.\u1B39abc',
      '\u1B3Aabc',
      'x \u1B3Cabc',
      '.\u1B42abc',
      '\u1B6Babc',
      'x \u1B6Cabc',
      '.\u1B6Dabc',
      '\u1B6Eabc',
      'x \u1B6Fabc',
      '.\u1B70abc',
      '\u1B71abc',
      'x \u1B72abc',
      '.\u1B73abc',
    ]) {
      expect(
          SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp(
              '[\u1B00-\u1B03\u1B34\u1B36-\u1B3A\u1B3C\u1B42\u1B6B-\u1B73]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus256 based balinese marks stays exact', () {
    for (final s in [
      '\u1B13\u1B00abc',
      '\u1B13\u1B34abc',
      '\u1B13\u1B3Aabc',
      '\u1B13\u1B42abc',
      '\u1B13\u1B73abc',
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
