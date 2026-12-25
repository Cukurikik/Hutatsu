import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('launch background bitmap src is PNG foreground, not adaptive icon', () {
    for (final path in const [
      'android/app/src/main/res/drawable/launch_background.xml',
      'android/app/src/main/res/drawable-v21/launch_background.xml',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src.contains('@mipmap/ic_launcher_torii_fg'), isTrue, reason: path);
      expect(src.contains('@mipmap/ic_launcher_torii"'), isFalse, reason: path);
    }
  });
}
