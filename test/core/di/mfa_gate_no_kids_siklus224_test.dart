import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mfa gate host has no kids leg siklus224', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('mfaGateContext: () {');
    final end = src.indexOf('isAccountTombstoned:', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(
      gate.contains(
        'isKids: !(profileStore?.isLoadedForCurrentUser ?? false)',
      ),
      isTrue,
    );
    expect(
      gate.contains(
        'identityLoaded: profileStore?.isLoadedForCurrentUser ?? false',
      ),
      isTrue,
    );
    expect(gate.contains('incognito: IncognitoMode.on'), isTrue);
  });
}
