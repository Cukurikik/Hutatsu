import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('manga reader warm next chapter host gate has no kids leg siklus177',
      () {
    final src = File(
      'lib/features/reader/manga_reader_page_loader.dart',
    ).readAsStringSync();
    final start = src.indexOf('void warmNextChapter');
    expect(start, greaterThanOrEqualTo(0));
    final gate = src.substring(start);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    // Satu-satunya leg isKids di file dicabut siklus177.
    expect('isKids'.allMatches(src).length, 0);
  });
}
