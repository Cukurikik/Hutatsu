import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus228 unassigned tag-plane chars are corrupt', () {
    for (final cp in [
      0xe0000,
      0xe0002,
      0xe001f,
      0xe0080,
      0xe00ff,
      0xe01f0,
      0xe0fff,
    ]) {
      final s = String.fromCharCode(cp);
      expect(
        SemanticRecoPolicy.isValidUpsertBatch({'a1': 'Judul${s}X'}),
        isFalse,
        reason: 'U+${cp.toRadixString(16)}',
      );
      expect(
        SemanticRecoPolicy.embeddingText({'title': 'Judul${s}X'}),
        'Judul X',
        reason: 'embed U+${cp.toRadixString(16)}',
      );
      expect(
        SemanticRecoPolicy.sanitizeFilters({'mediaType': 'ani${s}me'}),
        isEmpty,
        reason: 'filter U+${cp.toRadixString(16)}',
      );
    }
  });

  test('siklus228 Mongolian FVS, CJK selector and plain stay valid', () {
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(
        const {'a1': 'Mongol\u180B', 'b2': 'Judul Biasa'},
      ),
      isTrue,
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(
        {'a1': 'CJK${String.fromCharCode(0xe0100)}'},
      ),
      isTrue,
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'mediaType': 'anime'}),
      {'mediaType': 'anime'},
    );
  });
}
