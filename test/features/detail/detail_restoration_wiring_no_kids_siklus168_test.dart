import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail restoration wiring host gate has no kids leg siklus168', () {
    final src = File(
      'lib/features/detail/detail_restoration_wiring.dart',
    ).readAsStringSync();
    expect(src.contains('profiles.activeProfile.isKids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(
      src.contains('identityLoaded: profiles.isLoadedForCurrentUser,'),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(
      src.contains('isGuest: profiles.dataProfileId == kGuestProfileId,'),
      isTrue,
    );
    expect(
      src.contains('profileId: activeId == EntityId(kDefaultProfileId)'),
      isTrue,
    );
    expect(src.contains('identityLoaded: false,'), isTrue);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('incognito: true,'), isTrue);
    expect(src.contains('isGuest: true,'), isTrue);
    expect(src.contains('profileId: null,'), isTrue);
  });
}
