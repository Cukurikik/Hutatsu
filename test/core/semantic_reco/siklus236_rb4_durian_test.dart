// Siklus236: tanda baca prosa dulu dianggap basis, sehingga
// mark/selector/skin-tone sesudahnya dan joiner berdampingan
// tanda baca lolos embeddingText/isValidUpsertBatch/
// sanitizeFilters utuh. Tanda baca bukan basis; huruf, emoji,
// keycap # dan joiner internal sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus236 punctuation is no base for marks or joiners', () {
    for (final s in [
      '.\u0301abc',
      '(\uFE0Fabc',
      ',\u{1F3FB}abc',
      '!\u180Babc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0301\uFE0F\u180B]|\u{1F3FB}'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': 'x $s'}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
    for (final s in ['.\u200Dabc', 'abc\u200D.', '(\u200Cabc', 'abc\u200C)']) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u200C\u200D]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': 'x $s'}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus236 real bases and internal joiner stay exact', () {
    for (final s in [
      'e\u0301abc',
      '\u2764\uFE0Fabc',
      'a\u200Db',
      'a\u200Cb',
      '#\u20E3abc',
      '*\u20E3abc',
      '1\u20E3abc',
      '\u{1F1EE}\u{1F1E9}abc',
      'Hello, world!',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}), s,
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isTrue);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), {'genre': s});
    }
  });
}
