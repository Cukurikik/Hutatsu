import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('runtime quota nol gate Kids siklus74', () {
    final quota = File(
      'lib/core/hutatsu_plugin/runtime_quota/'
      'hutatsu_plugin_runtime_quota.dart',
    ).readAsStringSync();
    expect(quota.contains('isKidsProfile'), isFalse);
    expect(quota.contains('kidsProfile'), isFalse);
    final host = File(
      'lib/core/hutatsu_plugin/executor_host/'
      'hutatsu_plugin_executor_host.dart',
    ).readAsStringSync();
    expect(host.contains('isKidsProfile:'), isFalse);
  });
}
