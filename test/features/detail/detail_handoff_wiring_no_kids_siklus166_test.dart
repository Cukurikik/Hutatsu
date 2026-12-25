import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail handoff wiring host gate has no kids leg siklus166', () {
    final src = File(
      'lib/features/detail/detail_handoff_wiring.dart',
    ).readAsStringSync();
    expect(src.contains('profiles.activeProfile.isKids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(
      src.contains('identityLoaded: profiles.isLoadedForCurrentUser,'),
      isTrue,
    );
    expect(
      src.contains('isGuest: profiles.dataProfileId == kGuestProfileId,'),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('profileId: activeId == EntityId(kDefaultProfileId)'), isTrue);
  });
}
