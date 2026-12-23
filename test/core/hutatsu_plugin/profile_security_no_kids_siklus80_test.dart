import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('profile security plugin nol gate Kids siklus80', () {
    final src = File(
      'lib/core/hutatsu_plugin/profile_security/'
      'hutatsu_plugin_profile_security_plan.dart',
    ).readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('kids'), isFalse);
  });
}
