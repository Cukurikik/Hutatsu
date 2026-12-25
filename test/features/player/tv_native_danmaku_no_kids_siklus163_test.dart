import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tv native danmaku host gate has no kids leg siklus163', () {
    final src = File(
      'lib/features/player/tv_native_danmaku.dart',
    ).readAsStringSync();
    expect(src.contains('activeProfile.isKids'), isFalse);
    expect(src.contains('isKidsProfile: false,'), isTrue);
    expect(
      src.contains(
        'identityLoaded: _danmakuStore?.isLoadedForCurrentUser ?? false,',
      ),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('provenSafeContent: provenSafeTitle('), isTrue);
    expect(src.contains('adultToggleOn: _adultToggleOn(),'), isTrue);
  });
}
