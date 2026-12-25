import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('search filter adult gate host has no kids leg siklus215', () {
    final src = File(
      'lib/features/home/search_filter_sheet.dart',
    ).readAsStringSync();
    final start = src.indexOf('bool get _adultAllowed');
    final end = src.indexOf('static String _cap', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('adultMetadataAllowed'), isFalse);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('sl<PlaybackPrefs>().adultMetadata'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
  });
}
