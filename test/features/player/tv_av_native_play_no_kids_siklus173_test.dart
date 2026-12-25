import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tv av native play host gate has no kids leg siklus173', () {
    final src = File(
      'lib/features/player/tv_av_native_play.dart',
    ).readAsStringSync();
    expect(src.contains('activeProfile.isKids'), isFalse);
    expect(src.contains('isKidsProfile: false,'), isTrue);
    expect(
      src.contains(
        'identityLoaded: tvAvNativeDanmakuStore?.isLoadedForCurrentUser ?? false,',
      ),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('provenSafeContent:'), isTrue);
    expect(src.contains('adultToggleOn: tvAvNativeAdultToggleOn(),'), isTrue);
  });
}
