import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus230 cap drops lone regional indicator and trailing ZWJ', () {
    final ri = SemanticRecoPolicy.embeddingText({
      'title': '${'a' * 298}\u{1F1EF}\u{1F1F5}${'x' * 20}',
    });
    expect(ri, 'a' * 298);
    final zwj = SemanticRecoPolicy.embeddingText({
      'title': '${'a' * 297}\u{1F468}\u200D\u{1F469}${'x' * 20}',
    });
    expect(zwj, '${'a' * 297}\u{1F468}');
    expect(SemanticRecoPolicy.isValidUpsertBatch({'a1': ri}), isTrue);
    expect(SemanticRecoPolicy.isValidUpsertBatch({'a1': zwj}), isTrue);
  });

  test('siklus230 whole flag pair and plain text stay exact', () {
    final pair = SemanticRecoPolicy.embeddingText({
      'title': '${'a' * 296}\u{1F1EF}\u{1F1F5}${'x' * 20}',
    });
    expect(pair, '${'a' * 296}\u{1F1EF}\u{1F1F5}');
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Judul \u{1F1EF}\u{1F1F5} Biasa'}),
      'Judul \u{1F1EF}\u{1F1F5} Biasa',
    );
    expect(
      SemanticRecoPolicy.embeddingText({'title': 'Keluarga \u{1F468}\u200D\u{1F469}'}),
      'Keluarga \u{1F468}\u200D\u{1F469}',
    );
  });
}
