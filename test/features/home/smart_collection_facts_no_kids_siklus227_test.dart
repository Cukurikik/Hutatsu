import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('smart facts adult gate host has no kids leg siklus227', () {
    final src = File(
      'lib/features/home/smart_collection_facts.dart',
    ).readAsStringSync();
    final start = src.indexOf('factory SmartFactsBuilder.fromStores()');
    final end = src.indexOf('final bool adultAllowed;', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    // The Kids leg is gone: adult is the global adult-metadata
    // switch plus a loaded identity, like because-you/metadata.
    expect(gate.contains('adultMetadataAllowed'), isFalse);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('sl<PlaybackPrefs>().adultMetadata'), isTrue);
    // Identity fail-closed stays: no store / not loaded, no adult.
    expect(gate.contains('profiles != null'), isTrue);
    expect(gate.contains('profiles.isLoadedForCurrentUser'), isTrue);
  });
}
