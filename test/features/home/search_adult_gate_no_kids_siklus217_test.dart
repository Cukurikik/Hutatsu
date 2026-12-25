import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('search adult gate host has no kids leg siklus217', () {
    final src = File(
      'lib/features/home/search_screen.dart',
    ).readAsStringSync();
    final start = src.indexOf('late MetaFilters _metaFilters');
    final end = src.indexOf(');', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('adultMetadataAllowed'), isFalse);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('sl<PlaybackPrefs>().adultMetadata'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
  });
}
