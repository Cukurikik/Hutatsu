import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main() {
  test('siklus71: komentar share/app_intents tanpa gate Kids basi', () {
    for (final p in [
      'lib/features/share/open_link_service.dart',
      'lib/core/app_intents/quick_actions_service.dart',
      'lib/core/app_intents/spotlight_index.dart',
      'lib/core/app_intents/handoff_activity.dart',
    ]) {
      final src = File(p).readAsStringSync();
      expect(RegExp(r'kids', caseSensitive: false).hasMatch(src), isFalse,
          reason: p);
    }
  });
}
