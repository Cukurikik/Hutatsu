// RB4 siklus89 (jarum88): scanner literal-whole-value
// meta-gate -- paren-17, collection nesting sixteen
// levels (ternary branch fifteen), record nesting
// fourteen head/tail, named record nesting thirteen
// levels, ternary paren/record/named branches, as-cast
// generic fourteen levels, as paren literal and as
// record nest12 type innocent; handler inside
// paren-17/nested collection/record and member/as
// continuation flagged, literal content in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus89 block pins jarum88 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus89');
    expect(start, isNonNegative,
        reason: 'siklus89 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: (((((((((((((((((true))))))))))))))))));',
      r'($name: !(((((((((((((((((true))))))))))))))))));',
      r'($name: [[[[[[[[[[[[[[[[1]]]]]]]]]]]]]]]]);',
      r'($name: (1, (2, (3, (4, (5, (6, (7, (8, (9, (10, (11, (12, (13, (14, (15, 16))))))))))))))));',
      r'($name: (a: (b: (c: (d: (e: (f: (g: (h: (i: (j: (k: (l: (m: (x: 1)))))))))))))));',
      r'($name: cond ? [[[[[[[[[[[[[[[1]]]]]]]]]]]]]]] : [[[[[[[[[[[[[[[2]]]]]]]]]]]]]]]);',
      r'($name: cond ? ((((((((((((((((true)))))))))))))))) : false);',
      r'($name: [] as List<List<List<List<List<List<List<List<List<List<List<List<List<List<int>?>?>?>?>?>?>?>?>?>?>?>?>?>?);',
      r'($name: (((((((((((((((((1))))))))))))))))) as int?);',
      r'($name: (1, (2, (3, (4, (5, (6, (7, (8, (9, (10, (11, (12, (13, 14))))))))))))) as (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, int))))))))))))?);',
      r'($name: [[[[[[[[[[[[[[[[handler]]]]]]]]]]]]]]]]);',
      r'($name: [] as List<List<List<List<List<List<List<List<List<List<List<List<List<List<int>?>?>?>?>?>?>?>?>?>?>?>?>?>? == x ? handler : null);',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\(\(\(\(\(\(\(\(\(\(\(\(\(\(\(\(\('),
        reason: 'paren17 literal in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'literal collection nesting in tail');
    expect(src, contains(r'\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*'),
        reason: 'record nest14 head in tail');
    expect(
        src,
        contains(
            r'<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>'),
        reason: 'as-cast generic14 type in tail');
    expect(src, contains(r'\s+as\s+'),
        reason: 'as-cast literal in tail');
    expect(src, contains(r'(?![\w$])'),
        reason: 'as-cast type boundary in tail');
  });
}
