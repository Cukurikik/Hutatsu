// Siklus261: tanda Vedic Extensions Mn/Mc tanpa basis dulu
// lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus261 baseless vedic mn/mc marks dropped', () {
    final marks = [
      0x1CD0, 0x1CD1, 0x1CD2,
      ...Iterable.generate(0x15, (i) => 0x1CD4 + i),
      0x1CED, 0x1CF4, 0x1CF7, 0x1CF8, 0x1CF9,
    ];
    expect(marks.length, 29);
    for (final r in marks) {
      final m = String.fromCharCode(r);
      for (final s in ['${m}abc', 'x ${m}abc', '.${m}abc']) {
        expect(
            SemanticRecoPolicy.embeddingText({'title': s}),
            isNot(contains(RegExp(
                '[\\u1CD0-\\u1CD2\\u1CD4-\\u1CE8\\u1CED\\u1CF4\\u1CF7-\\u1CF9]'))),
            reason: s.runes.toString());
        expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
        expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
      }
    }
  });
  test('siklus261 based vedic marks stays exact', () {
    for (final s in [
      '\u0905\u1CD0abc',
      '\u0905\u1CD2abc',
      '\u0905\u1CE8abc',
      '\u0905\u1CEDabc',
      '\u0905\u1CF4abc',
      '\u0905\u1CF7abc',
      '\u0905\u1CF9abc',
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
