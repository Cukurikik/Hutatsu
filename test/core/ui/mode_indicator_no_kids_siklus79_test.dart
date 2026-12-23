import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mode indicator nol gate Kids siklus79', () {
    final src = File('lib/core/ui/mode_indicator.dart').readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('Kids'), isFalse);
    expect(src.contains('kids'), isFalse);
    expect(src.contains('child_care'), isFalse);
    expect(src.contains('viewer_profile'), isFalse);
  });
}
