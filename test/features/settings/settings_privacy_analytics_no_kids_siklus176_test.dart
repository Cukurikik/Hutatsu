import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings privacy analytics host gate has no kids leg siklus176', () {
    final src = File(
      'lib/features/settings/settings_privacy.dart',
    ).readAsStringSync();
    final start = src.indexOf('bool get _canEnableAnalytics');
    final end = src.indexOf('bool get _remoteConfigOn');
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('isLoggedIn'), isTrue);
    expect(gate.contains('needsReconnect'), isTrue);
    // Leg activeProfile.isKids terakhir dicabut siklus223.
    expect('activeProfile.isKids'.allMatches(src).length, 0);
  });
}
