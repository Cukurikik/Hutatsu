import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('metadata adult gate host has no kids leg siklus212', () {
    final src = File(
      'lib/core/zmode/metadata_repository.dart',
    ).readAsStringSync();
    final start = src.indexOf('bool _adultAllowed()');
    final end = src.indexOf('bool get supportsFilters', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('adultMetadataAllowed'), isFalse);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('sl<PlaybackPrefs>().adultMetadata'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
  });
}
