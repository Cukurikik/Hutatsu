import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('because you tracker seed host gate has no kids leg siklus226', () {
    final src = File(
      'lib/features/home/cubit/because_you_inputs.dart',
    ).readAsStringSync();
    final start = src.indexOf('List<BecauseYouPick> becauseYouPicks({');
    expect(start, greaterThanOrEqualTo(0));
    final body = src.substring(start);
    // The Kids leg is gone from the host: no activeProfile.isKids
    // read anywhere in the picks assembly.
    expect(body.contains('activeProfile.isKids'), isFalse);
    // Profile-identity fence stays: tracker seeds only the
    // default profile, other profiles never seed from it.
    expect(body.contains('profileId == kDefaultProfileId'), isTrue);
    // Identity fail-closed stays: no store / not loaded, no row.
    expect(
      body.contains('profiles == null || !profiles.isLoadedForCurrentUser'),
      isTrue,
    );
    // Adult gate stays no-kids: adult metadata + loaded identity.
    expect(
      body.contains('adultMetadata && profiles.isLoadedForCurrentUser'),
      isTrue,
    );
    // Incognito still hides the row outright.
    expect(body.contains('if (IncognitoMode.on) return const [];'), isTrue);
  });
}
