
// Siklus235: ZWNJ lepas + FVS Mongolian tanpa basis dulu lolos
// embeddingText/isValidUpsertBatch/sanitizeFilters utuh. Dangling
// ZWNJ cermin ZWJ, FVS cermin mark tanpa basis; a-ZWNJ-b dan
// Mongolian+FVS sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus235 dangling ZWNJ and baseless FVS dropped/rejected', () {
    for (final s in ['\u200Cabc', 'abc\u200C', 'a \u200C b']) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains('\u200C')), reason: s.codeUnits.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': 'x $s'}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
    for (final s in ['\u180Babc', 'a \u180C b', '\u180D']) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u180B-\u180D]'))),
          reason: s.codeUnits.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': 'x $s'}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus235 internal ZWNJ and Mongolian FVS stay exact', () {
    expect(SemanticRecoPolicy.embeddingText({'title': 'a\u200Cb'}), 'a\u200Cb');
    expect(SemanticRecoPolicy.embeddingText({'title': '\u1820\u180B'}),
        '\u1820\u180B');
    expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': 'a\u200Cb'}), isTrue);
    expect(SemanticRecoPolicy.sanitizeFilters({'genre': 'a\u200Cb'}),
        {'genre': 'a\u200Cb'});
  });
}
