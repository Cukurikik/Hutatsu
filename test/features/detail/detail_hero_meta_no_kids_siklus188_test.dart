import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail hero meta host gate has no kids leg siklus188', () {
    final src =
        File('lib/features/detail/detail_hero_meta.dart').readAsStringSync();
    // Age gate deleted totally: classification seam is gone.
    expect(src.contains('detailIsKidsProfile'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('Widget detailProfileAware'), isTrue);
    expect(src.contains('isRegistered<ViewerProfileStore>'), isTrue);
    expect(src.contains('identityRevision'), isTrue);
  });
}
