import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/personal/personal_title_store.dart';

void main() {
  test('personal title gate has no kids leg siklus157', () {
    final gate =
        File('lib/core/personal/personal_title_store.dart')
            .readAsStringSync();
    final detail =
        File('lib/features/detail/detail_personal_section.dart')
            .readAsStringSync();
    expect(gate.contains('isKids'), isFalse);
    expect(detail.contains('isKids'), isFalse);
    expect(
      personalTitleAllowed(
        profileLoaded: true,
        incognito: false,
      ),
      isTrue,
    );
    expect(
      personalTitleAllowed(
        profileLoaded: false,
        incognito: false,
      ),
      isFalse,
    );
    expect(
      personalTitleAllowed(
        profileLoaded: true,
        incognito: true,
      ),
      isFalse,
    );
  });
}
