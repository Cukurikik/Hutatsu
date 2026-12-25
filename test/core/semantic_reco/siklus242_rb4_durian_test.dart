// Siklus242: combining Tibetan/Khmer/Malayalam tanpa basis
// dulu lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus242 baseless tibetan khmer malayalam combining dropped', () {
    for (final s in [
      '\u0F71abc',
      'x \u0F84abc',
      '.\u0F86abc',
      '\u0F90abc',
      'x \u17C6abc',
      '\u17D1abc',
      '\u17D3abc',
      '\u0D41abc',
      'x \u0D4Dabc',
      '.\u0D3Babc',
      '\u0D62abc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0F71-\u0F7D\u0F80-\u0F84\u0F86\u0F87\u0F90-\u0FBC\u17B7-\u17BD\u17C6\u17C9-\u17D3\u17DD\u0D00\u0D01\u0D3B\u0D3C\u0D41-\u0D44\u0D4D\u0D62\u0D63]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus242 based tibetan khmer malayalam combining stays exact', () {
    for (final s in [
      '\u0F40\u0F71abc',
      '\u0F40\u0F84\u0F40abc',
      '\u1780\u17C6abc',
      '\u1780\u17D2\u1780abc',
      '\u0D15\u0D41abc',
      '\u0D15\u0D4D\u0D15abc',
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
