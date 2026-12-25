// Siklus252: spacing Mc Sundanese/Buginese/Meetei Mayek
// Extensions tanpa basis dulu lolos embeddingText/
// isValidUpsertBatch/sanitizeFilters utuh. Tanpa basis
// korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus252 baseless sundanese buginese meetei-ext spacing dropped', () {
    for (final s in [
      '\u1B82abc',
      'x \u1BA1abc',
      '.\u1BA6abc',
      '\u1BAAabc',
      '\u1A19abc',
      'x \u1A1Aabc',
      '.\uAAEBabc',
      '\uAAEFabc',
      'x \uAAF5abc',
      '\u1BA7abc',
      '.\uAAEEabc',
    ]) {
      expect(
          SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp(
              '[\u1B82\u1BA1\u1BA6\u1BA7\u1BAA\u1A19\u1A1A\uAAEB\uAAEE\uAAEF\uAAF5]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus252 based sundanese buginese meetei-ext spacing stays exact', () {
    for (final s in [
      '\u1B83\u1B82abc',
      '\u1B83\u1BAAabc',
      '\u1A00\u1A19abc',
      '\u1A00\u1A1Aabc',
      '\uAAE0\uAAEBabc',
      '\uAAE0\uAAF5abc',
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
