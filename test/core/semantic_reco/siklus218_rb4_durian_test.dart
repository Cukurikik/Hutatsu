import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus218 embedding cap never splits a surrogate pair', () {
    final title = SemanticRecoPolicy.embeddingText(
      {'title': '${'a' * 299}\u{1F600}tail'},
    );
    expect(title, 'a' * 299);
    final synopsis = SemanticRecoPolicy.embeddingText(
      {'synopsis': '${'b' * 1499}\u{1F600}tail'},
    );
    expect(synopsis, 'b' * 1499);
  });

  test('siklus218 whole pair inside cap and plain cap unchanged', () {
    final pair = SemanticRecoPolicy.embeddingText(
      {'title': '${'a' * 298}\u{1F600}tail'},
    );
    expect(pair, '${'a' * 298}\u{1F600}');
    final plain = SemanticRecoPolicy.embeddingText({'title': 'c' * 400});
    expect(plain, 'c' * 300);
  });
}
