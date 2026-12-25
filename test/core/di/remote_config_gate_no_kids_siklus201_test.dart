import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('remote config gate host has no kids leg siklus201', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('RemoteConfigGate remoteConfigGate()');
    final end = src.indexOf('registerSingleton<RemoteConfigService>', start);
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
    expect(gate.contains('optedOut: RemoteConfigOptOut.optedOut'), isTrue);
  });
}
