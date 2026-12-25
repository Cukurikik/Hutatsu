import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('download center panel host gate has no kids leg siklus167', () {
    final src = File(
      'lib/features/downloads/download_center_panel.dart',
    ).readAsStringSync();
    expect(src.contains('profiles.activeProfile.isKids'), isFalse);
    expect(src.contains('isKids: false,'), isTrue);
    expect(
      src.contains('identityLoaded: profiles.isLoadedForCurrentUser,'),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('activeProfileId: profiles.activeId,'), isTrue);
    expect(src.contains('identityLoaded: false,'), isTrue);
    expect(src.contains('isKids: true,'), isTrue);
    expect(src.contains('incognito: true,'), isTrue);
    expect(src.contains('activeProfileId: null,'), isTrue);
  });
}
