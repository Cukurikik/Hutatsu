import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('quarantine promotion nol gate Kids siklus75', () {
    final src = File(
      'lib/core/hutatsu_plugin/extension/'
      'hutatsu_quarantine_promotion.dart',
    ).readAsStringSync();
    expect(src.contains('isKidsProfile'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
  });
}
