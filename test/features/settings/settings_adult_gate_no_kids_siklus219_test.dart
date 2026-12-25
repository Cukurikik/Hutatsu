import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings adult gate host has no kids leg siklus219', () {
    final src = File(
      'lib/features/settings/settings_privacy.dart',
    ).readAsStringSync();
    final start = src.indexOf('SettingsAdultGate get _adultGate');
    final end = src.indexOf('bool get _canEnableAdult', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('signedInHealthy'), isTrue);
    expect(gate.contains('incognito: IncognitoMode.on'), isTrue);
  });
}
