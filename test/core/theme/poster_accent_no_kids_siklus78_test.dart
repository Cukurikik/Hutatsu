import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('poster accent nol gate Kids siklus78', () {
    for (final path in [
      'lib/core/theme/poster_accent.dart',
      'lib/core/theme/theme_controller.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src.contains('isKids'), isFalse, reason: path);
      expect(src.contains('Kids'), isFalse, reason: path);
    }
  });
}
