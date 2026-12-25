import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail tv host gate has no kids leg siklus171', () {
    final src = File(
      'lib/features/detail/detail_screen_tv.dart',
    ).readAsStringSync();
    expect(src.contains('detailIsKidsProfile()'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('detailKidsClassification('), isFalse);
    expect(src.contains('DetailKidsClassification'), isFalse);
    expect(src.contains('detailProfileAware(buildTv)'), isTrue);
  });
}
