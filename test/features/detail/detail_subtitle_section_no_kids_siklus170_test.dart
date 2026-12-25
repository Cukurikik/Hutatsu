import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail subtitle host gate has no kids leg siklus170', () {
    final src = File(
      'lib/features/detail/detail_subtitle_section.dart',
    ).readAsStringSync();
    expect(src.contains('detailIsKidsProfile()'), isFalse);
    expect(src.contains("import 'detail_hero_meta.dart';"), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(
      src.contains('sl.isRegistered<ViewerProfileStore>() &&'),
      isTrue,
    );
    expect(
      src.contains('sl<ViewerProfileStore>().isLoadedForCurrentUser;'),
      isTrue,
    );
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('profileLoaded: profileLoaded,'), isTrue);
    expect(src.contains('nsfwAllowed:'), isTrue);
    expect(src.contains('detailPrefetchNsfwAllowed('), isTrue);
  });
}
