// Siklus263: tanda Arabic/Mandaic/Arabic Extended-B Mn tanpa
// basis dulu lolos embeddingText/isValidUpsertBatch/
// sanitizeFilters utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus263 baseless arabic mandaic mn marks dropped', () {
    final marks = [
      ...Iterable.generate(0x0B, (i) => 0x0610 + i),
      ...Iterable.generate(0x03, (i) => 0x0859 + i),
      ...Iterable.generate(0x08, (i) => 0x0898 + i),
      ...Iterable.generate(0x18, (i) => 0x08CA + i),
      ...Iterable.generate(0x1D, (i) => 0x08E3 + i),
    ];
    expect(marks.length, 75);
    for (final r in marks) {
      final m = String.fromCharCode(r);
      for (final s in ['${m}abc', 'x ${m}abc', '.${m}abc']) {
        expect(
            SemanticRecoPolicy.embeddingText({'title': s}),
            isNot(contains(RegExp(
                '[\\u0610-\\u061A\\u0859-\\u085B\\u0898-\\u089F'
                '\\u08CA-\\u08E1\\u08E3-\\u08FF]'))),
            reason: s.runes.toString());
        expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
        expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
      }
    }
  });
  test('siklus263 based arabic mandaic marks stays exact', () {
    for (final s in [
      '\u0627\u0610abc',
      '\u0627\u061Aabc',
      '\u0840\u0859abc',
      '\u0840\u085Babc',
      '\u0627\u0898abc',
      '\u0627\u089Fabc',
      '\u0627\u08CAabc',
      '\u0627\u08E1abc',
      '\u0627\u08E3abc',
      '\u0627\u08FFabc',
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
