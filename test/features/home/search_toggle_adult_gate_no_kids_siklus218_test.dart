import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('search adult toggle gate host has no kids leg siklus218', () {
    final src = File(
      'lib/features/home/search_screen.dart',
    ).readAsStringSync();
    final start = src.indexOf('if (widget.scope == SearchScope.library');
    final end = src.indexOf('_adultToggleWidget()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('adultMetadataAllowed'), isFalse);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('sl<PlaybackPrefs>().adultMetadata'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
  });
}
