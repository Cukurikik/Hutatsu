// RB4 siklus82 (jarum81): scanner literal-whole-value
// meta-gate -- paren-10, collection nesting nine levels
// (ternary branch eight), record nesting seven levels
// head/tail, named record nesting six levels, ternary
// paren/record/named branches, as-cast generic seven
// levels, as paren literal and as record nest5 type
// innocent; handler inside paren-10/nested collection/
// record and member/as continuation flagged, literal
// content in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus82 block pins jarum81 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus82');
    expect(start, isNonNegative,
        reason: 'siklus82 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: ((((((((((true)))))))))));',
      r'($name: !((((((((((true)))))))))));',
      r'($name: [[[[[[[[[1]]]]]]]]]);',
      r'($name: ((((((((1, 2), 3), 4), 5), 6), 7), 8), 9));',
      r'($name: (1, (2, (3, (4, (5, (6, (7, (8, 9)))))))));',
      r'($name: (a: (b: (c: (d: (e: (f: (x: 1))))))));',
      r'($name: cond ? [[[[[[[[1]]]]]]]] : [[[[[[[[2]]]]]]]]);',
      r'($name: cond ? (((((((((true))))))))) : false);',
      r'($name: [] as List<List<List<List<List<List<List<int>?>?>?>?>?>?>?);',
      r'($name: ((((((((((1)))))))))) as int?);',
      r'($name: (1, (2, (3, (4, (5, (6, 7)))))) as (int, (int, (int, (int, (int, (int, int))))))?);',
      r'($name: [[[[[[[[[handler]]]]]]]]]);',
      r'($name: (1, (2, (3, (4, (5, (6, (7, (8, handler)))))))));',
      r'($name: [] as List<List<List<List<List<List<List<int>?>?>?>?>?>?>? == x ? handler : null);',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\(\(\(\(\(\(\(\(\(\('),
        reason: 'paren10 literal in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'literal collection nesting in tail');
    expect(src, contains(r'\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*'),
        reason: 'record nest7 head in tail');
    expect(
        src,
        contains(
            r'<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>'),
        reason: 'as-cast generic7 type in tail');
    expect(src, contains(r'\s+as\s+'),
        reason: 'as-cast literal in tail');
    expect(src, contains(r'(?![\w$])'),
        reason: 'as-cast type boundary in tail');
  });
}
