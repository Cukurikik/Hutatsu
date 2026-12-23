// RB4 siklus86 (jarum85): scanner literal-whole-value
// meta-gate -- paren-14, collection nesting thirteen
// levels (ternary branch twelve), record nesting eleven
// head/tail, named record nesting ten levels, ternary
// paren/record/named branches, as-cast generic eleven
// levels, as paren literal and as record nest9 type
// innocent; handler inside paren-14/nested collection/
// record and member/as continuation flagged, literal
// content in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus86 block pins jarum85 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus86');
    expect(start, isNonNegative,
        reason: 'siklus86 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: ((((((((((((((true)))))))))))))));',
      r'($name: !((((((((((((((true)))))))))))))));',
      r'($name: [[[[[[[[[[[[[1]]]]]]]]]]]]]);',
      r'($name: (1, (2, (3, (4, (5, (6, (7, (8, (9, (10, (11, (12, 13)))))))))))));',
      r'($name: (a: (b: (c: (d: (e: (f: (g: (h: (i: (j: (x: 1))))))))))));',
      r'($name: cond ? [[[[[[[[[[[[1]]]]]]]]]]]] : [[[[[[[[[[[[2]]]]]]]]]]]]);',
      r'($name: cond ? (((((((((((((true))))))))))))) : false);',
      r'($name: [] as List<List<List<List<List<List<List<List<List<List<List<int>?>?>?>?>?>?>?>?>?>?>?);',
      r'($name: ((((((((((((((1)))))))))))))) as int?);',
      r'($name: (1, (2, (3, (4, (5, (6, (7, (8, (9, (10, 11)))))))))) as (int, (int, (int, (int, (int, (int, (int, (int, (int, int)))))))))?);',
      r'($name: [[[[[[[[[[[[[handler]]]]]]]]]]]]]);',
      r'($name: [] as List<List<List<List<List<List<List<List<List<List<List<int>?>?>?>?>?>?>?>?>?>?>? == x ? handler : null);',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\(\(\(\(\(\(\(\(\(\(\(\(\(\('),
        reason: 'paren14 literal in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'literal collection nesting in tail');
    expect(src, contains(r'\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*'),
        reason: 'record nest11 head in tail');
    expect(
        src,
        contains(
            r'<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>'),
        reason: 'as-cast generic11 type in tail');
    expect(src, contains(r'\s+as\s+'),
        reason: 'as-cast literal in tail');
    expect(src, contains(r'(?![\w$])'),
        reason: 'as-cast type boundary in tail');
  });
}
