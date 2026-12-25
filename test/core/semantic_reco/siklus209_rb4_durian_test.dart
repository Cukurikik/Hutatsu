import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/semantic_reco/semantic_recommendation.dart';

void main() {
  test('filter values with the wrong type per key are dropped', () {
    expect(
      SemanticRecoPolicy.sanitizeFilters({
        'mediaType': 42,
        'genre': 7,
        'language': 3,
        'yearFrom': '2020',
        'yearTo': '2024',
      }),
      isEmpty,
    );
  });

  test('correctly typed filter values are unchanged', () {
    expect(
      SemanticRecoPolicy.sanitizeFilters({
        'mediaType': 'anime',
        'genre': '  action  ',
        'language': 'id',
        'yearFrom': 2020,
        'yearTo': 2024,
      }),
      {
        'mediaType': 'anime',
        'genre': 'action',
        'language': 'id',
        'yearFrom': 2020,
        'yearTo': 2024,
      },
    );
    expect(
      SemanticRecoPolicy.sanitizeFilters({'yearFrom': 1800, 'yearTo': 2200}),
      isEmpty,
    );
  });
}
