import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detail tv stage host gate has no kids leg siklus164', () {
    final src = File(
      'lib/features/detail/detail_tv_stage.dart',
    ).readAsStringSync();
    expect(src.contains('detailIsKidsProfile()'), isFalse);
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('itemIsAdult: item.isAdult,'), isTrue);
    expect(src.contains('ageRating: state.badges?.ageRating,'), isTrue);
    expect(
      src.contains('genres: [...item.genres, ...detail.genres],'),
      isTrue,
    );
    expect(src.contains('ageRating: state.badges?.ageRating,'), isTrue);
  });
}
