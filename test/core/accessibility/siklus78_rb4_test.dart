// RB4 siklus78 (jarum77): scanner literal-whole-value
// meta-gate -- paren-6, collection nesting five levels
// (ternary branch four), record nesting three levels
// head/tail, named record nesting two levels and
// as-cast generic three levels innocent; handler inside
// paren-6/nested collection/record and member/as
// continuation flagged, literal content in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus78 block pins jarum77 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus78');
    expect(start, isNonNegative,
        reason: 'siklus78 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: ((((((true)))))));',
      r'($name: !((((((true)))))));',
      r'($name: [[[[[1]]]]]);',
      r'($name: ((((1, 2), 3), 4), 5));',
      r'($name: (1, (2, (3, (4, 5)))));',
      r'($name: (inner: (mid: (x: 1))));',
      r'($name: cond ? [[[[1]]]] : [[[[2]]]]);',
      r'($name: [] as List<List<List<int>?>?>?);',
      r'($name: [[[[[1]]]]].isEmpty ? handler : null);',
      r'($name: [[[[[handler]]]]]);',
      r'($name: (1, (2, (3, handler))));',
      r'($name: [] as List<List<List<int>?>?>? == x ? handler : null);',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\(\(\(\(\(\('),
        reason: 'paren6 literal in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'literal collection nesting in tail');
    expect(src, contains(r'\(\(\(\(\s*'),
        reason: 'record nest3 head in tail');
    expect(src, contains(r'<[^<>]*(?:<[^<>]*(?:<[^<>]*>[^<>]*)*>[^<>]*)*>'),
        reason: 'as-cast generic3 type in tail');
    expect(src, contains(r'\s+as\s+'),
        reason: 'as-cast literal in tail');
    expect(src, contains(r'(?![\w$])'),
        reason: 'as-cast type boundary in tail');
  });
}
