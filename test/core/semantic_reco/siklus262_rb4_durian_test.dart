// Siklus262: tanda Thaana/NKo/Samaritan Mn tanpa basis dulu
// lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus262 baseless thaana nko samaritan mn marks dropped', () {
    final marks = [
      ...Iterable.generate(0x0B, (i) => 0x07A6 + i),
      ...Iterable.generate(0x09, (i) => 0x07EB + i),
      0x07FD,
      ...Iterable.generate(0x04, (i) => 0x0816 + i),
      ...Iterable.generate(0x09, (i) => 0x081B + i),
      ...Iterable.generate(0x03, (i) => 0x0825 + i),
      ...Iterable.generate(0x05, (i) => 0x0829 + i),
    ];
    expect(marks.length, 42);
    for (final r in marks) {
      final m = String.fromCharCode(r);
      for (final s in ['${m}abc', 'x ${m}abc', '.${m}abc']) {
        expect(
            SemanticRecoPolicy.embeddingText({'title': s}),
            isNot(contains(RegExp(
                '[\\u07A6-\\u07B0\\u07EB-\\u07F3\\u07FD'
                '\\u0816-\\u0819\\u081B-\\u0823\\u0825-\\u0827'
                '\\u0829-\\u082D]'))),
            reason: s.runes.toString());
        expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
        expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
      }
    }
  });
  test('siklus262 based thaana nko samaritan marks stays exact', () {
    for (final s in [
      '\u0780\u07A6abc',
      '\u0780\u07B0abc',
      '\u07C1\u07EBabc',
      '\u07C1\u07F3abc',
      '\u07C1\u07FDabc',
      '\u0800\u0816abc',
      '\u0800\u0819abc',
      '\u0800\u0823abc',
      '\u0800\u0827abc',
      '\u0800\u082Dabc',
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
