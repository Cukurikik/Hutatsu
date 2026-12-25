import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail screen prefetch host gate has no kids leg siklus175', () {
    final src = File(
      'lib/features/detail/detail_screen.dart',
    ).readAsStringSync();
    // Prefetch gateOpen leg dicabut; 4 leg klasifikasi build residual.
    expect('detailIsKidsProfile()'.allMatches(src).length, 0);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('detailPrefetchBlock('), isTrue);
    expect(src.contains('incognito: IncognitoMode.on,'), isTrue);
    expect(src.contains('itemIsAdult: item.isAdult,'), isTrue);
    expect(src.contains('detailIsAdult: detail.isAdult,'), isTrue);
    expect(src.contains('ageRating: request.ageRating,'), isTrue);
    expect(src.contains('dataSaver: DataSaverPrefs.enabled,'), isTrue);
    expect(src.contains('DetailPrefetchBlock.none'), isTrue);
  });
}
