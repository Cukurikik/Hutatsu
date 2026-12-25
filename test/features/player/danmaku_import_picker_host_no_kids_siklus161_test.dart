import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('danmaku import picker host gate has no kids leg siklus161', () {
    final src = File(
      'lib/features/player/player_screen_sheets.dart',
    ).readAsStringSync();
    expect(src.contains('activeProfile.isKids'), isFalse);
    expect(src.contains('isKidsProfile: false,'), isTrue);
    expect(
      src.contains('identityLoaded: profiles?.isLoadedForCurrentUser ?? false,'),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('contentProvenSafe: false,'), isTrue);
  });
}
