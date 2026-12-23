// RB4 siklus76 (jarum76): scanner literal-whole-value
// meta-gate -- paren-5, collection/record nesting
// beyond two/one levels, ternary invocation/member-call
// condition with collection/record branches and as-cast
// generic nullable innocent; handler inside nested
// collection/record and member/as continuation flagged,
// literal collection/record content in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus76 block pins jarum76 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus76');
    expect(start, isNonNegative,
        reason: 'siklus76 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: (((((true))))));',
      r'($name: !(((((true))))));',
      r'($name: [[[[1]]]]);',
      r'($name: (((1, 2), 3), 4));',
      r'($name: (inner: (x: 1)));',
      r'($name: check() ? true : false);',
      r'($name: cond ? [1] : [2]);',
      r'($name: cond ? (1, 2) : (3, 4));',
      r'($name: [] as List<int>?);',
      r'($name: [[[[1]]]].isEmpty ? handler : null);',
      r'($name: [[[[handler]]]]);',
      r'($name: (1, (2, handler)));',
      r'($name: [] as List<int>? == x ? handler : null);',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\(\(\(\(\('),
        reason: 'paren5 literal in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'literal collection nesting in tail');
    expect(src, contains(r'\(\(\(\s*'),
        reason: 'record nest2 head in tail');
    expect(src, contains(r'(?:\s*(?:\?\.)?\s*\([^()]*\)'),
        reason: 'ternary invocation condition in tail');
    expect(src, contains(r'\s+as\s+'),
        reason: 'as-cast literal in tail');
    expect(src, contains(r'(?![\w$])'),
        reason: 'as-cast type boundary in tail');
  });
}
