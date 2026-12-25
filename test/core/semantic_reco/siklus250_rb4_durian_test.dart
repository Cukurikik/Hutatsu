// Siklus250: spacing Mc Saurashtra/Javanese/Balinese tanpa
// basis dulu lolos embeddingText/isValidUpsertBatch/
// sanitizeFilters utuh. Tanpa basis korup; berbasas sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';
void main() {
  test('siklus250 baseless saurashtra javanese balinese spacing dropped', () {
    for (final s in [
      '\uA880abc',
      'x \uA881abc',
      '.\uA8B4abc',
      '\uA8C3abc',
      '\uA983abc',
      'x \uA9B4abc',
      '.\uA9BAabc',
      '\uA9C0abc',
      '\u1B04abc',
      'x \u1B35abc',
      '.\u1B3Babc',
      '\u1B44abc',
    ]) {
      expect(
          SemanticRecoPolicy.embeddingText({'title': s}),
          isNot(contains(RegExp(
              '[\uA880\uA881\uA8B4-\uA8C3\uA983\uA9B4\uA9B5\uA9BA\uA9BB\uA9BE-\uA9C0\u1B04\u1B35\u1B3B\u1B3D-\u1B41\u1B43\u1B44]'))),
          reason: s.runes.toString());
      expect(SemanticRecoPolicy.isValidUpsertBatch({'id1': s}), isFalse);
      expect(SemanticRecoPolicy.sanitizeFilters({'genre': s}), isEmpty);
    }
  });
  test('siklus250 based saurashtra javanese balinese spacing stays exact', () {
    for (final s in [
      '\uA892\uA880abc',
      '\uA892\uA8C3abc',
      '\uA984\uA983abc',
      '\uA984\uA9C0abc',
      '\u1B13\u1B04abc',
      '\u1B13\u1B44abc',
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
