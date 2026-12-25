import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ios bg gate host has no kids leg siklus204', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('gate: () => IosBgGate(');
    final end = src.indexOf('onRefresh:', start);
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
    expect(gate.contains('supported: iosBackgroundTasksSupported'), isTrue);
    expect(
      gate.contains(
        'identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser',
      ),
      isTrue,
    );
    expect(gate.contains('optedIn: sl<DownloadPrefs>().bgTasksEnabled'), isTrue);
    expect(gate.contains('wifiOnly: sl<DownloadPrefs>().bgWifiOnly'), isTrue);
    expect(gate.contains('incognito: IncognitoMode.on'), isTrue);
    expect(gate.contains('identityKey:'), isTrue);
    expect(gate.contains('ownerKey'), isTrue);
    expect(gate.contains('dataProfileId'), isTrue);
  });
}
