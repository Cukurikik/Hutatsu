// RB4 siklus79 (jarum78): scanner literal-whole-value
// meta-gate -- paren-7, collection nesting six levels
// (ternary branch five), record nesting four levels
// head/tail, named record nesting three levels, ternary
// paren/record/named branches, as-cast generic four
// levels, as paren literal and as record nest type
// innocent; handler inside paren-7/nested collection/
// record and member/as continuation flagged, literal
// content in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus79 block pins jarum78 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus79');
    expect(start, isNonNegative,
        reason: 'siklus79 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: (((((((true))))))));',
      r'($name: !(((((((true))))))));',
      r'($name: [[[[[[1]]]]]]);',
      r'($name: (((((1, 2), 3), 4), 5), 6));',
      r'($name: (1, (2, (3, (4, (5, 6))))));',
      r'($name: (a: (b: (c: (x: 1)))));',
      r'($name: cond ? [[[[[1]]]]] : [[[[[2]]]]]);',
      r'($name: cond ? ((((((true)))))) : false);',
      r'($name: [] as List<List<List<List<int>?>?>?>?);',
      r'($name: ((((1)))) as int?);',
      r'($name: (1, (2, (3, 4))) as (int, (int, (int, int)))?);',
      r'($name: [[[[[[handler]]]]]]);',
      r'($name: (1, (2, (3, (4, handler)))));',
      r'($name: [] as List<List<List<List<int>?>?>?>? == x ? handler : null);',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\(\(\(\(\(\(\('),
        reason: 'paren7 literal in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'literal collection nesting in tail');
    expect(src, contains(r'\(\(\(\(\(\s*'),
        reason: 'record nest4 head in tail');
    expect(
        src,
        contains(
            r'<[^<>]*(?:<[^<>]*(?:<[^<>]*(?:<[^<>]*>[^<>]*)*>[^<>]*)*>[^<>]*)*>'),
        reason: 'as-cast generic4 type in tail');
    expect(src, contains(r'\s+as\s+'),
        reason: 'as-cast literal in tail');
    expect(src, contains(r'(?![\w$])'),
        reason: 'as-cast type boundary in tail');
  });
}
