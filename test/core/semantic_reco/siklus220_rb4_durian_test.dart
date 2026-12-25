import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('siklus220 control or url or email filter values drop fail-closed', () {
    expect(
      SemanticRecoPolicy.sanitizeFilters({
        'genre': 'a\nb',
        'language': 'x@y.com',
        'mediaType': 'https://evil.example/x',
        'yearFrom': 2020,
      }),
      {'yearFrom': 2020},
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({
        'genre': 'Slice of Life',
        'language': ' id ',
        'mediaType': 'anime',
      }),
      {'genre': 'Slice of Life', 'language': 'id', 'mediaType': 'anime'},
    );
  });
}
