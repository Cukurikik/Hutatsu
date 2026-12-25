import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('digest policy adult gate uses adult toggle not kids leg siklus229', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('digestPolicy = ()');
    expect(start, greaterThanOrEqualTo(0));
    final wiring = src.substring(start, src.indexOf('};', start));
    // The Kids leg hidden behind the profile getter is gone:
    // adult is the global adult-metadata switch plus a loaded
    // identity, like because-you/smart facts/metadata.
    expect(wiring.contains('adultMetadataAllowed'), isFalse);
    expect(wiring.contains('isKids'), isFalse);
    expect(wiring.contains('sl<PlaybackPrefs>().adultMetadata'), isTrue);
    expect(wiring.contains('Hive.isBoxOpen(PlaybackPrefs.boxName)'), isTrue);
    // Identity/incognito/profile fail-closed legs stay exactly.
    expect(wiring.contains('profiles.isLoadedForCurrentUser'), isTrue);
    expect(wiring.contains('incognito: IncognitoMode.on'), isTrue);
    expect(wiring.contains('activeProfileId: ProfileId(profiles.activeId)'),
        isTrue);
  });
}
