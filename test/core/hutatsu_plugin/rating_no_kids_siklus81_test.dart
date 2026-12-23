import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rating plugin nol gate Kids siklus81', () {
    final src = File(
      'lib/core/hutatsu_plugin/metadata/'
      'hutatsu_plugin_rating_plan.dart',
    ).readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('kids'), isFalse);
  });
}
