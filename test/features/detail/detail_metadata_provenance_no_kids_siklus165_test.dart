import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail metadata provenance host gate has no kids leg siklus165', () {
    final src = File(
      'lib/features/detail/detail_metadata_provenance.dart',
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
    expect(src.contains('isIncognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('adultToggle18: prefs.nsfwSources,'), isTrue);
    expect(
      src.contains(
        'if (profiles == null || prefs == null) return DetailMetaGate.restricted;',
      ),
      isTrue,
    );
  });
}
