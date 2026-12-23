// RB4 siklus101 (jarum100): scanner literal-whole-value
// meta-gate -- paren-29, collection nesting twenty-eight
// levels (ternary branch twenty-seven), record nesting
// twenty-six head/tail, named record nesting twenty-five
// levels, ternary paren/record/named branches, as-cast
// generic twenty-six levels, as paren literal and as
// record nest24 type innocent; handler inside
// paren-29/nested collection/record and member/as
// continuation flagged, literal content in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus101 block pins jarum100 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus101');
    expect(start, isNonNegative,
        reason: 'siklus101 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'final r = ($name: (((((((((((((((((((((((((((((true))))))))))))))))))))))))))))));',
      r'W($name: !(((((((((((((((((((((((((((((true))))))))))))))))))))))))))))));',
      r'final r = ($name: [[[[[[[[[[[[[[[[[[[[[[[[[[[[1]]]]]]]]]]]]]]]]]]]]]]]]]]]]);',
      r'final r = ($name: (1, (2, (3, (4, (5, (6, (7, (8, (9, (10, (11, (12, (13, (14, (15, (16, (17, (18, (19, (20, (21, (22, (23, (24, (25, (26, 27)))))))))))))))))))))))))));',
      r'final r = ($name: (a: (b: (c: (d: (e: (f: (g: (h: (i: (j: (k: (l: (m: (n: (o: (p: (q: (r: (s: (t: (u: (v: (w: (x: (y: (z: 1)))))))))))))))))))))))))));',
      r'W($name: cond ? [[[[[[[[[[[[[[[[[[[[[[[[[[[1]]]]]]]]]]]]]]]]]]]]]]]]]]] : [[[[[[[[[[[[[[[[[[[[[[[[[[[2]]]]]]]]]]]]]]]]]]]]]]]]]]]);',
      r'W($name: cond ? ((((((((((((((((((((((((((((true)))))))))))))))))))))))))))) : false);',
      r'W($name: [] as List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<int>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?);',
      r'W($name: (((((((((((((((((((((((((((((1))))))))))))))))))))))))))))) as int?);',
      r'W($name: (1, (2, (3, (4, (5, (6, (7, (8, (9, (10, (11, (12, (13, (14, (15, (16, (17, (18, (19, (20, (21, (22, (23, (24, (25, 26))))))))))))))))))))))))) as (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, int))))))))))))))))))))))))?);',
      r'W($name: [[[[[[[[[[[[[[[[[[[[[[[[[[[[handler]]]]]]]]]]]]]]]]]]]]]]]]]]]]);',
      r'W($name: [] as List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<int>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>? == x ? handler : null);',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\(' * 29),
        reason: 'paren29 literal in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'literal collection nesting in tail');
    expect(src, contains(r'\(\s*' * 26),
        reason: 'record nest26 head in tail');
    expect(src, contains(r'<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>'),
        reason: 'as-cast generic26 type in tail');
    expect(src, contains(r'\s+as\s+'),
        reason: 'as-cast literal in tail');
    expect(src, contains(r'(?![\w$])'),
        reason: 'as-cast type boundary in tail');
  });
}
