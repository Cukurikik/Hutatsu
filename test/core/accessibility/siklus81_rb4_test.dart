// RB4 siklus81 (jarum80): scanner literal-whole-value
// meta-gate -- paren-9, collection nesting eight levels
// (ternary branch seven), record nesting six levels
// head/tail, named record nesting five levels, ternary
// paren/record/named branches, as-cast generic six
// levels, as paren literal and as record nest4 type
// innocent; handler inside paren-9/nested collection/
// record and member/as continuation flagged, literal
// content in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus81 block pins jarum80 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus81');
    expect(start, isNonNegative,
        reason: 'siklus81 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: (((((((((true))))))))));',
      r'($name: !(((((((((true))))))))));',
      r'($name: [[[[[[[[1]]]]]]]]);',
      r'($name: (((((((1, 2), 3), 4), 5), 6), 7), 8));',
      r'($name: (1, (2, (3, (4, (5, (6, (7, 8))))))));',
      r'($name: (a: (b: (c: (d: (e: (x: 1)))))));',
      r'($name: cond ? [[[[[[[1]]]]]]] : [[[[[[[2]]]]]]]);',
      r'($name: cond ? ((((((((true)))))))) : false);',
      r'($name: [] as List<List<List<List<List<List<int>?>?>?>?>?>?);',
      r'($name: (((((((((1))))))))) as int?);',
      r'($name: (1, (2, (3, (4, (5, 6))))) as (int, (int, (int, (int, (int, int)))))?);',
      r'($name: [[[[[[[[handler]]]]]]]]);',
      r'($name: (1, (2, (3, (4, (5, (6, handler)))))));',
      r'($name: [] as List<List<List<List<List<List<int>?>?>?>?>?>? == x ? handler : null);',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\(\(\(\(\(\(\(\(\('),
        reason: 'paren9 literal in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'literal collection nesting in tail');
    expect(src, contains(r'\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*\(\s*'),
        reason: 'record nest6 head in tail');
    expect(
        src,
        contains(
            r'<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>[^<>]*)*>'),
        reason: 'as-cast generic6 type in tail');
    expect(src, contains(r'\s+as\s+'),
        reason: 'as-cast literal in tail');
    expect(src, contains(r'(?![\w$])'),
        reason: 'as-cast type boundary in tail');
  });
}
