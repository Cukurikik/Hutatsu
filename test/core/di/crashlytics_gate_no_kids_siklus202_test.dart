import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('crashlytics gate host has no kids leg siklus202', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('CrashlyticsGate crashlyticsGate()');
    final end = src.indexOf('registerSingleton<CrashlyticsService>', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(
      gate.contains(
        'isKids: !sl<ViewerProfileStore>().isLoadedForCurrentUser',
      ),
      isTrue,
    );
    expect(
      gate.contains(
        'identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser',
      ),
      isTrue,
    );
    expect(gate.contains('signedInHealthy:'), isTrue);
    expect(gate.contains('needsReconnect'), isTrue);
    expect(gate.contains('incognito: IncognitoMode.on'), isTrue);
    expect(gate.contains('optedOut: CrashlyticsOptOut.optedOut'), isTrue);
    expect(gate.contains('debugBuild: kDebugMode'), isTrue);
  });
}
