import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tv remote plugin nol gate Kids siklus76', () {
    final src = File(
      'lib/core/tv/hutatsu_tv_remote_plugin.dart',
    ).readAsStringSync();
    expect(src.contains('isKidsProfile'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(src.contains('Kids'), isFalse);
  });
}
