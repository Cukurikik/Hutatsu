import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings bg tiles host has no kids leg siklus223', () {
    final src = File(
      'lib/features/settings/settings_privacy.dart',
    ).readAsStringSync();
    final start = src.indexOf('bool get _bgTilesVisible');
    final end = src.indexOf('SettingsAdultGate get _adultGate', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('iosBackgroundTasksSupported'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    // Fondasi eksekusi IosBgGate sudah no-kids: isKids hanya
    // berarti identity belum loaded, fail-closed utuh.
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    final bgStart = injector.indexOf('IosBgGate(');
    expect(bgStart, greaterThanOrEqualTo(0));
    final bgGate = injector.substring(bgStart, bgStart + 600);
    expect(bgGate.contains('identityLoaded:'), isTrue);
    expect(bgGate.contains('optedIn:'), isTrue);
    expect(bgGate.contains('incognito: IncognitoMode.on'), isTrue);
    expect(
      bgGate.contains(
        'isKids: !sl<ViewerProfileStore>().isLoadedForCurrentUser',
      ),
      isTrue,
    );
  });
}
