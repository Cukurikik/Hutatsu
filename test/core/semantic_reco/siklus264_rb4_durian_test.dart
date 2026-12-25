// Siklus264: sisa tanda Mc/Mn/Me BMP di bawah A900 tanpa basis
// dulu lolos embeddingText/isValidUpsertBatch/sanitizeFilters
// utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus264 baseless bmp remainder marks dropped', () {
    final marks = <int>[
      ...Iterable.generate(7, (i) => 0x0483 + i), 0x09FE, 0x0ECE,
      ...Iterable.generate(2, (i) => 0x0F18 + i), 0x0F35, 0x0F37, 0x0F39, 0x0F7E,
      ...Iterable.generate(3, (i) => 0x0F8D + i), 0x0FC6,
      ...Iterable.generate(3, (i) => 0x135D + i), 0x180F,
      ...Iterable.generate(2, (i) => 0x1885 + i), 0x18A9,
      ...Iterable.generate(3, (i) => 0x2CEF + i), 0x2D7F,
      ...Iterable.generate(6, (i) => 0x302A + i),
      ...Iterable.generate(2, (i) => 0x3099 + i),
      ...Iterable.generate(4, (i) => 0xA66F + i),
      ...Iterable.generate(10, (i) => 0xA674 + i),
      ...Iterable.generate(2, (i) => 0xA69E + i),
      ...Iterable.generate(2, (i) => 0xA6F0 + i), 0xA802, 0xA806, 0xA80B,
      ...Iterable.generate(5, (i) => 0xA823 + i), 0xA82C,
      ...Iterable.generate(2, (i) => 0xA8C4 + i),
      ...Iterable.generate(18, (i) => 0xA8E0 + i), 0xA8FF,
    ];
    expect(marks.length, 86);
    for (final r in marks) {
      final m = String.fromCharCode(r);
      for (final s in ['${m}abc', 'x ${m}abc', '.${m}abc']) {
        expect(SemanticRecoPolicy.embeddingText({'title': s}),
            isNot(contains(m)), reason: s.runes.toString());
        expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
        expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
      }
    }
  });
  test('siklus264 based bmp remainder marks stays exact', () {
    for (final s in [
      '\u0430\u0483abc', '\u0430\u0489abc', '\u09AC\u09FEabc',
      '\u0E81\u0ECEabc', '\u0F40\u0F18abc', '\u0F40\u0F35abc',
      '\u0F40\u0F8Dabc', '\u0F40\u0FC6abc', '\u1200\u135Dabc',
      '\u1820\u180Fabc', '\u1820\u1885abc', '\u2C80\u2CEFabc',
      '\u2D30\u2D7Fabc', '\u4E00\u302Aabc', '\u3042\u3099abc',
      '\u0430\uA66Fabc', '\u0430\uA674abc', '\u0430\uA69Eabc',
      '\uA6A0\uA6F0abc', '\uA800\uA802abc', '\uA800\uA823abc',
      '\uA8A0\uA8C4abc', '\u0905\uA8E0abc', '\u0905\uA8FFabc',
      'e\u0301abc', 'Hello, world!',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}), s,
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isTrue);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), {'genre': s});
    }
  });
}
