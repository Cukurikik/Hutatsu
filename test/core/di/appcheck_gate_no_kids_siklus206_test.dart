import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('appcheck gate host has no kids leg siklus206', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('void syncAppCheckGate()');
    final end = src.indexOf('void syncPerformanceGate()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(
      gate.contains('isKids: !profiles.isLoadedForCurrentUser'),
      isTrue,
    );
    expect(gate.contains('firebaseReady: Analytics.firebaseReady'), isTrue);
    expect(gate.contains('auth.status != AuthStatus.unknown'), isTrue);
    expect(gate.contains('profiles.isLoadedForCurrentUser'), isTrue);
    expect(
      gate.contains('signedIn: auth.isLoggedIn && !auth.needsReconnect'),
      isTrue,
    );
    expect(gate.contains('incognito: IncognitoMode.on'), isTrue);
  });
}
