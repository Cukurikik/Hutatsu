import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail offline cache host gate has no kids leg siklus174', () {
    final src = File(
      'lib/features/detail/detail_offline_cache.dart',
    ).readAsStringSync();
    expect(src.contains('activeProfile.isKids'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(
      src.contains('profileLoaded: profiles.isLoadedForCurrentUser,'),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    // Siklus228: the adult leg is the adult-metadata switch plus
    // a loaded identity, not the profile-kind getter.
    expect(src.contains('profiles.adultMetadataAllowed'), isFalse);
    expect(src.contains('sl<PlaybackPrefs>().adultMetadata'), isTrue);
    expect(src.contains('nsfwAllowed: nsfw,'), isTrue);
  });
}
