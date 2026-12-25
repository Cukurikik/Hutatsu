import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('because you adult gate host has no kids leg siklus211', () {
    final src = File(
      'lib/features/home/cubit/because_you_inputs.dart',
    ).readAsStringSync();
    final start = src.indexOf('final adultMetadata =');
    final end = src.indexOf('final myList =', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('adultMetadataAllowed'), isFalse);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('sl<PlaybackPrefs>().adultMetadata'), isTrue);
    expect(gate.contains('profiles.isLoadedForCurrentUser'), isTrue);
    // Identity + incognito fail-closed guards above the gate stay intact.
    expect(
      src.contains('if (profiles == null || !profiles.isLoadedForCurrentUser)'),
      isTrue,
    );
    expect(src.contains('if (IncognitoMode.on) return const [];'), isTrue);
  });
}
