import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail offline adult gate host has no kids leg siklus228', () {
    final src = File(
      'lib/features/detail/detail_offline_cache.dart',
    ).readAsStringSync();
    final start = src.indexOf('DetailOfflineGate currentDetailOfflineGate()');
    expect(start, greaterThanOrEqualTo(0));
    final gate = src.substring(start);
    // The Kids leg is gone: adult is the global adult-metadata
    // switch plus a loaded identity, like because-you/smart facts.
    expect(gate.contains('profiles.adultMetadataAllowed'), isFalse);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('sl<PlaybackPrefs>().adultMetadata'), isTrue);
    expect(gate.contains('Hive.isBoxOpen(PlaybackPrefs.boxName)'), isTrue);
    // Identity/incognito/nsfw fail-closed legs stay exactly.
    expect(gate.contains('profiles.isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('incognito: IncognitoMode.on'), isTrue);
    expect(gate.contains('sl<PlaybackPrefs>().nsfwSources'), isTrue);
    expect(gate.contains('DetailOfflineGate.closed'), isTrue);
  });
}
