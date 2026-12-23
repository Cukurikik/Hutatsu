import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main() {
  test('siklus69: spotlight/quick gate tanpa isKids', () {
    for (final p in [
      'lib/core/app_intents/spotlight_index.dart',
      'lib/core/app_intents/quick_actions_service.dart',
    ]) {
      expect(File(p).readAsStringSync(), isNot(contains('isKids')), reason: p);
    }
  });
}
