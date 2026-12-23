import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main() {
  test('siklus73: komentar public_asset_image tanpa gate Kids basi', () {
    final src =
        File('lib/core/public_assets/public_asset_image.dart')
            .readAsStringSync();
    expect(RegExp(r'kids', caseSensitive: false).hasMatch(src), isFalse);
    expect(src, contains('incognito'));
  });
}
