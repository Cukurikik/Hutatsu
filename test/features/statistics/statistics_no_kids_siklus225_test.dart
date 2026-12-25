import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('statistics host has no kids leg siklus225', () {
    final src = File(
      'lib/features/statistics/statistics_screen.dart',
    ).readAsStringSync();
    final start = src.indexOf('bool get _isKids');
    final end = src.indexOf('bool get _incognito', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('!sl.isRegistered<ViewerProfileStore>()'), isTrue);
    expect(
      gate.contains('!sl<ViewerProfileStore>().isLoadedForCurrentUser'),
      isTrue,
    );
    expect(src.contains('kidsSafeOnly: _isKids'), isTrue);
  });
}
