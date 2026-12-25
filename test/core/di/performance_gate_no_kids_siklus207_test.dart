import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('performance gate host has no kids leg siklus207', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('void syncPerformanceGate()');
    final end = src.indexOf('void syncLogPrivacyGate()', start);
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
    expect(
      gate.contains('optedOut: sl<PlaybackPrefs>().analyticsOptOut'),
      isTrue,
    );
    expect(gate.contains('identityKey:'), isTrue);
    expect(gate.contains('profiles.activeId'), isTrue);
  });
}
