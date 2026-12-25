import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('danmaku player overlay host gate has no kids leg siklus162', () {
    final src = File(
      'lib/features/player/danmaku_player_overlay.dart',
    ).readAsStringSync();
    expect(src.contains('activeProfile.isKids'), isFalse);
    expect(src.contains('isKidsProfile: false,'), isTrue);
    expect(
      src.contains('identityLoaded: _store?.isLoadedForCurrentUser ?? false,'),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('provenSafeContent: widget.provenSafeContent,'), isTrue);
    expect(src.contains('adultToggleOn: _adultToggleOn(prefs),'), isTrue);
  });
}
