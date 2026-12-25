import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus225 invisible filler and separators are corrupt', () {
    for (final cp in [
      0x034f, 0x115f, 0x1160, 0x17b4, 0x17b5, 0x2028, 0x2029, 0x2800,
      0x3164, 0xffa0, 0xfffc,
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

  test('siklus225 plain text, newline, ZWNJ and NBSP stay valid', () {
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(
        const {'a1': 'Judul Biasa\nbaris dua', 'b2': 'action drama'},
      ),
      isTrue,
    );
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(const {'a1': 'می\u200Cخواهم'}),
      isTrue,
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'mediaType': 'anime'}),
      {'mediaType': 'anime'},
    );
  });
}
