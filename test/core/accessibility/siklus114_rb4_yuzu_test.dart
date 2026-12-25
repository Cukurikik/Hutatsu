// RB4 siklus114 (jarum106): scanner literal-whole-value
// meta-gate -- paren-35, collection nesting thirty-four
// levels (ternary branch thirty-three), record nesting
// thirty-two head/tail, named record nesting thirty-one
// levels, ternary paren/record/named branches, as-cast
// generic thirty-two levels, as paren literal and as
// record nest30 type innocent; handler inside
// paren-35/nested collection/record and member/as
// continuation flagged, literal content in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus114 block pins jarum106 forms', () {
    final src = File(
      'test/features/notify/notify_write_deadline_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus114');
    expect(start, isNonNegative,
        reason: 'siklus114 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'final r = ($name: (((((((((((((((((((((((((((((((((((true))))))))))))))))))))))))))))))))))));',
      r'W($name: !(((((((((((((((((((((((((((((((((((true))))))))))))))))))))))))))))))))))));',
      r'final r = ($name: [[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[1]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]);',
      r'final r = ($name: (1, (2, (3, (4, (5, (6, (7, (8, (9, (10, (11, (12, (13, (14, (15, (16, (17, (18, (19, (20, (21, (22, (23, (24, (25, (26, (27, (28, (29, (30, (31, (32, 33)))))))))))))))))))))))))))))))));',
      r'final r = ($name: (a: (b: (c: (d: (e: (f: (g: (h: (i: (j: (k: (l: (m: (n: (o: (p: (q: (r: (s: (t: (u: (v: (w: (x: (y: (z: (aa: (ab: (ac: (ad: (ae: (af: 1)))))))))))))))))))))))))))))))));',
      r'W($name: cond ? [[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[1]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]] : [[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[2]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]);',
      r'W($name: cond ? ((((((((((((((((((((((((((((((((((true)))))))))))))))))))))))))))))))))) : false);',
      r'W($name: [] as List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<int>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?);',
      r'W($name: (((((((((((((((((((((((((((((((((((1))))))))))))))))))))))))))))))))))) as int?);',
      r'W($name: (1, (2, (3, (4, (5, (6, (7, (8, (9, (10, (11, (12, (13, (14, (15, (16, (17, (18, (19, (20, (21, (22, (23, (24, (25, (26, (27, (28, (29, (30, (31, 32))))))))))))))))))))))))))))))) as (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, (int, int))))))))))))))))))))))))))))))?);',
      r'W($name: [[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[handler]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]);',
      r'W($name: [] as List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<List<int>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>?>? == x ? handler : null);',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\(' * 35),
        reason: 'paren35 literal in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'literal collection nesting in tail');
    expect(src, contains(r'\(\s*' * 32),
        reason: 'record nest32 head in tail');
    expect(src, contains(r'<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>'),
        reason: 'as-cast generic32 type in tail');
    expect(src, contains(r'\s+as\s+'),
        reason: 'as-cast literal in tail');
    expect(src, contains(r'(?![\w$])'),
        reason: 'as-cast type boundary in tail');
  });
}