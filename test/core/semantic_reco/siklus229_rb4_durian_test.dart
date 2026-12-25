import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus229 private-use chars are corrupt', () {
    for (final cp in [
      0xe000,
      0xe001,
      0xf8ff,
      0xf0000,
      0xffffd,
      0x100000,
      0x10fffd,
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

  test('siklus229 FVS, joiners, NBSP, VS and plain stay valid', () {
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(
        const {
          'a1': 'Mongol\u180B\u180C\u180D\u180F',
          'b2': 'Judul\u200C\u200D\u00A0Biasa\uFE0F',
        },
      ),
      isTrue,
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'mediaType': 'anime'}),
      {'mediaType': 'anime'},
    );
  });
}
