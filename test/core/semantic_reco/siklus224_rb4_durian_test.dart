import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus224 C1 and non-orthographic Cf text is corrupt', () {
    for (final cp in [
      0x0085, 0x009f, 0x00ad, 0x061c, 0x180e, 0x206a, 0x206f, 0xfff9,
      0xe0001, 0x13430, 0x1d173,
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
    }
    // A filter label is a catalog label: bidi/C1 in it is corrupt,
    // dropped fail-closed like the C0 controls already were.
    expect(
      SemanticRecoPolicy.sanitizeFilters({'mediaType': 'ani\u202Eme'}),
      isEmpty,
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'mediaType': 'ani\u0085me'}),
      isEmpty,
    );
  });

  test('siklus224 plain text, newline and ZWNJ stay valid', () {
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(
        const {'a1': 'Judul Biasa\nbaris dua', 'b2': 'action drama'},
      ),
      isTrue,
    );
    // ZWNJ is real orthography in Persian/Arabic titles, not
    // corrupt format data: it stays.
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
