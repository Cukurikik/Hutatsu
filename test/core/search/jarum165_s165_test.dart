import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/search/typo_tolerant_match.dart';

void main() {
  test('jarum165 numeric prefix is identity, not a typo match', () {
    expect(tokenMatchScore('202', '2024'), 0);
    expect(typoMatchScore('season 202', 'Season 2024'), 0);
  });
  test('jarum165 negative edit budget never reads as exact', () {
    expect(boundedEditDistance('frieren', 'naruto', -1), greaterThan(0));
    expect(boundedEditDistance('frieren', 'frieren', -1), greaterThan(0));
  });
  test('jarum165 valid scores preserved exactly', () {
    expect(tokenMatchScore('2024', '2024'), 1);
    expect(tokenMatchScore('frie', 'frieren'), 0.9);
    expect(boundedEditDistance('titan', 'titna', 1), 1);
  });
}
