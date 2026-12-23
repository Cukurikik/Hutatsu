import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main() {
  test('siklus72: komentar android_share_intent tanpa gate Kids basi', () {
    final src = File('lib/core/share/android_share_intent.dart').readAsStringSync();
    expect(RegExp(r'kids', caseSensitive: false).hasMatch(src), isFalse);
  });
}
