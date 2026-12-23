import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main() {
  test('siklus70: shareOpenGate tanpa isKids', () {
    for (final p in [
      'lib/core/app_intents/share_link.dart',
      'lib/features/share/open_link_service.dart',
    ]) {
      expect(File(p).readAsStringSync(), isNot(contains('isKids')), reason: p);
    }
  });
}
