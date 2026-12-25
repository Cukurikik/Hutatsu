import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('danmaku native payload host gate has no kids leg siklus172', () {
    final src = File(
      'lib/features/player/danmaku_native_payload.dart',
    ).readAsStringSync();
    expect(src.contains('activeProfile.isKids'), isFalse);
    expect(src.contains('isKidsProfile: false,'), isTrue);
    expect(
      src.contains('identityLoaded: profiles?.isLoadedForCurrentUser ?? false,'),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('contentProvenSafe: false,'), isTrue);
    expect(src.contains('adultToggleEnabled:'), isTrue);
    expect(src.contains('isKidsProfile: gate.isKidsProfile,'), isTrue);
  });
}
