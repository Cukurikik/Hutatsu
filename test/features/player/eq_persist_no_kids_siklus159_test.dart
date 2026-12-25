import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('eq persist gate has no kids leg siklus159', () {
    final src =
        File('lib/features/player/player_controller_failover.dart')
            .readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('viewer_profile'), isFalse);
    expect(
      src.contains('bool get eqPersistAllowed => !IncognitoMode.on;'),
      isTrue,
    );
  });
}
