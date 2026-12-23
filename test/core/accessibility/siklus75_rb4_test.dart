// RB4 siklus75 (jarum75): scanner literal-whole-value
// meta-gate -- paren-4/ternary-literal-branch/nested
// record literals innocent, triple-nested collection,
// const/record nested member and number cascade
// continuations flagged, nested lookahead in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus75 block pins jarum75 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus75');
    expect(start, isNonNegative,
        reason: 'siklus75 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: ((((true)))));',
      r'($name: !((((true)))));',
      r'($name: cond ? true : false)',
      r'($name: ((1, 2), 3));',
      r'($name: ((((handler)))));',
      r'($name: [[[1]]].isEmpty ? handler : null)',
      r'($name: const ((1, 2), 3).\$1 > 0 ? handler : null)',
      r'($name: 1..toString() == x ? handler : null)',
      r'($name: -1..abs() > 0 ? handler : null)',
      r'($name: cond ? handler : true)',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\(\(\(\('),
        reason: 'paren4 literal in tail');
    expect(src, contains(r'\.(?!\.)'),
        reason: 'cascade-safe number token in tail');
    expect(src, contains(r'(?!(?:null|true|false)\b)'),
        reason: 'ternary literal branch guard in tail');
    expect(src, contains(r'(?!(?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)'),
        reason: 'nested record lookahead in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'two-level collection nesting in tail');
  });
}
