import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('genres adult gate host has no kids leg siklus213', () {
    final src = File(
      'lib/features/home/genres_screen.dart',
    ).readAsStringSync();
    final start = src.indexOf('bool get _adultAllowed');
    final end = src.indexOf('void initState()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('adultMetadataAllowed'), isFalse);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('sl<PlaybackPrefs>().adultMetadata'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
  });
}
