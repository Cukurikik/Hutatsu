// nullIfEmpty (ronde 33): empty becomes null, non-empty is the value
// itself — identical object for collections, concrete type preserved.

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/null_if_empty.dart';

void main() {
  group('String.nullIfEmpty', () {
    test('empty string becomes null', () {
      expect(''.nullIfEmpty, isNull);
    });

    test('non-empty string is returned unchanged', () {
      expect('en'.nullIfEmpty, 'en');
    });

    test('whitespace-only string is kept (no trimming)', () {
      expect(' '.nullIfEmpty, ' ');
    });

    test('nullable receiver composes with ?. (null and empty both null)',
        () {
      String? viaNullable(String? value) => value?.nullIfEmpty;
      expect(viaNullable(null), isNull);
      expect(viaNullable(''), isNull);
      expect(viaNullable('token'), 'token');
    });
  });

  group('Iterable.nullIfEmpty', () {
    test('empty list becomes null', () {
      expect(<int>[].nullIfEmpty, isNull);
    });

    test('non-empty list is the identical object, typed as List', () {
      final list = <int>[1, 2];
      final List<int>? result = list.nullIfEmpty;
      expect(identical(result, list), isTrue);
    });

    test('empty set becomes null, non-empty set is identical', () {
      expect(<int>{}.nullIfEmpty, isNull);
      final set = <int>{1};
      expect(identical(set.nullIfEmpty, set), isTrue);
    });
  });

  group('Map.nullIfEmpty', () {
    test('empty map becomes null', () {
      expect(<String, String>{}.nullIfEmpty, isNull);
    });

    test('non-empty map is the identical object, typed as Map', () {
      final map = <String, String>{'Referer': 'https://example.com'};
      final Map<String, String>? result = map.nullIfEmpty;
      expect(identical(result, map), isTrue);
    });
  });
}
