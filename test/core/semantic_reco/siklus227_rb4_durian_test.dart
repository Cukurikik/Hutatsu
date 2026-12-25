import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus227 replacement and unassigned specials are corrupt', () {
    for (final cp in [0x2065, 0xfff0, 0xfff8, 0xfffd]) {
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

  test('siklus227 variation selector and plain text stay valid', () {
    expect(
      SemanticRecoPolicy.isValidUpsertBatch(
        const {'a1': 'Cinta \u2764\uFE0F', 'b2': 'Judul Biasa'},
      ),
      isTrue,
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'mediaType': 'anime'}),
      {'mediaType': 'anime'},
    );
  });
}
