// Siklus241: combining Tamil/Myanmar tanpa basis dulu lolos
// embeddingText/isValidUpsertBatch/sanitizeFilters utuh.
// Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus241 baseless tamil myanmar combining dropped rejected', () {
    for (final s in [
      '\u0B82abc',
      'x \u0BC0abc',
      '.\u0BCDabc',
      '\u102Dabc',
      'x \u1039abc',
      '\u103Dabc',
      '\u1058abc',
      '\u1071abc',
      '\u1082abc',
      '\u109Dabc',
    ]) {
      expect(SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp('[\u0B82\u0BC0\u0BCD\u102D-\u1030\u1032-\u1037\u1039\u103A\u103D\u103E\u1058\u1059\u105E-\u1060\u1071-\u1074\u1082\u1085\u1086\u108D\u109D]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus241 based tamil myanmar combining stays exact', () {
    for (final s in [
      '\u0B95\u0BCDabc',
      '\u0B95\u0BC0abc',
      '\u1000\u102Dabc',
      '\u1000\u1039\u1000abc',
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
