import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail sensitive media host gate has no kids leg siklus169', () {
    final src = File(
      'lib/features/detail/detail_media_gallery.dart',
    ).readAsStringSync();
    expect(src.contains('activeProfile.isKids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(
      src.contains('sl.isRegistered<ViewerProfileStore>() &&'),
      isTrue,
    );
    expect(
      src.contains('sl<ViewerProfileStore>().isLoadedForCurrentUser,'),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('detailSensitiveMediaAllowedNow'), isTrue);
    expect(src.contains('isKids'), isFalse);
  });
}
