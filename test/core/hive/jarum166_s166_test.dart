import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hive/hive_key.dart';

void main() {
  group('jarum166 hiveKey maxBytes kecil', () {
    test('hash muat batas kecil dan tetap stabil/berbeda', () {
      final a = hiveKey('x' * 900, maxBytes: 20);
      final b = hiveKey('y' * 900, maxBytes: 20);
      expect(utf8.encode(a).length, lessThanOrEqualTo(20));
      expect(a, hiveKey('x' * 900, maxBytes: 20));
      expect(a, isNot(b));
      expect(utf8.encode(hiveKey('x' * 900, maxBytes: 33)).length,
          lessThanOrEqualTo(33));
    });
    test('maxBytes mustahil fail-closed', () {
      expect(() => hiveKey('x' * 900, maxBytes: 2), throwsArgumentError);
      // maxBytes 0 = sentinel force-hash caller lama (bookmark/
      // page-mark), bukan budget mustahil: hash 34 byte persis.
      expect(hiveKey('x' * 900, maxBytes: 0), hiveKey('x' * 900));
      expect(hiveKey('short', maxBytes: 0).length, 34);
      expect(() => hiveKey('x' * 900, maxBytes: -5), throwsArgumentError);
    });
    test('nilai sah persis dipertahankan', () {
      expect(hiveKey('abc'), 'abc');
      expect(hiveKey('a' * 255), 'a' * 255);
      final full = hiveKey('x' * 900, maxBytes: 34);
      expect(full.length, 34);
      expect(full, hiveKey('x' * 900));
      expect(hiveKey('short', maxBytes: 20), 'short');
    });
  });
}
