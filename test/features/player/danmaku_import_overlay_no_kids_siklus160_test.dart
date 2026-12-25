import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('danmaku import overlay host gate has no kids leg siklus160', () {
    final src = File(
      'lib/features/player/player_screen_watch.dart',
    ).readAsStringSync();
    expect(src.contains('activeProfile.isKids'), isFalse);
    expect(src.contains('!gate.isKidsProfile'), isFalse);
    expect(src.contains('isKidsProfile: false,'), isTrue);
    expect(
      src.contains('identityLoaded: store?.isLoadedForCurrentUser ?? false,'),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
  });
}
