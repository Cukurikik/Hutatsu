// Siklus254: Mc/Mn Limbu/Buginese tanpa basis dulu
// lolos embeddingText/isValidUpsertBatch/
// sanitizeFilters utuh. Tanpa basis korup; berbasas
// sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus254 baseless limbu buginese marks dropped', () {
    for (final s in [
      '\u1920abc',
      'x \u1921abc',
      '.\u1922abc',
      '\u1927abc',
      'x \u1928abc',
      '.\u1932abc',
      '\u1939abc',
      'x \u193Aabc',
      '.\u193Babc',
      '\u1A17abc',
      'x \u1A18abc',
      '.\u1A1Babc',
    ]) {
      expect(
          SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp(
              '[\u1920-\u1922\u1927\u1928\u1932\u1939-\u193B\u1A17\u1A18\u1A1B]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus254 based limbu buginese marks stays exact', () {
    for (final s in [
      '\u1901\u1920abc',
      '\u1901\u1928abc',
      '\u1901\u193Babc',
      '\u1A00\u1A17abc',
      '\u1A00\u1A1Babc',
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
