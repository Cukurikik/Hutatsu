// Siklus257: Mn Sundanese tanpa basis dulu lolos
// embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus257 baseless sundanese marks dropped', () {
    for (final s in [
      '\u1B80abc',
      'x \u1B81abc',
      '.\u1BA2abc',
      '\u1BA3abc',
      'x \u1BA4abc',
      '.\u1BA5abc',
      '\u1BA8abc',
      'x \u1BA9abc',
      '.\u1BABabc',
      '\u1BACabc',
      'x \u1BADabc',
    ]) {
      expect(
          SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp(
              '[\u1B80-\u1B81\u1BA2-\u1BA5\u1BA8-\u1BA9\u1BAB-\u1BAD]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus257 based sundanese marks stays exact', () {
    for (final s in [
      '\u1B8A\u1B80abc',
      '\u1B8A\u1BA4abc',
      '\u1B8A\u1BA8abc',
      '\u1B8A\u1BABabc',
      '\u1B8A\u1BADabc',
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
