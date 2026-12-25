import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus226 noncharacters are corrupt catalog text', () {
    for (final cp in [
      0xfdd0, 0xfdef, 0xfffe, 0xffff, 0x1fffe, 0x1ffff, 0x10fffe, 0x10ffff,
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

  test('siklus226 plain text, newline, ZWNJ and NBSP stay valid', () {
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
