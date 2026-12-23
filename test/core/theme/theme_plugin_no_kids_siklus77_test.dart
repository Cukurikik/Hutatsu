import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('theme plugin nol gate Kids siklus77', () {
    final src = File(
      'lib/core/theme/hutatsu_theme_plugin.dart',
    ).readAsStringSync();
    expect(src.contains('isKidsProfile'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(src.contains('Kids'), isFalse);
  });
}
