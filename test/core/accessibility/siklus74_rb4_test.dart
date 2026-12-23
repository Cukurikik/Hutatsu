// RB4 siklus74 (jarum74): scanner literal-whole-value
// meta-gate -- triple-paren/const-record literal innocent,
// literal continued by member/index/is/as/arithmetic or
// signed exponent flagged, collection/record/const
// continuation lookahead in tail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus74 block pins jarum74 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus74');
    expect(start, isNonNegative,
        reason: 'siklus74 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: (((true))))',
      r'($name: (((-1))))',
      r'($name: !((true)))',
      r'($name: const ((1, 2)))',
      r'($name: (((handler))))',
      r'($name: [].isEmpty ? handler : null)',
      r'($name: [1][0] > 0 ? handler : null)',
      r'($name: (1, 2).\$1 > 0 ? handler : null)',
      r'($name: 1e-3 > 0 ? handler : null)',
      r'($name: true is bool ? handler : null)',
      r'($name: [] is List ? handler : null)',
      r'($name: 1 + 2 > 0 ? handler : null)',
      r'($name: null?.call() ?? handler)',
      r'($name: () == x ? handler : null)',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(src, contains(r'\bis\b|\bas\b'),
        reason: 'is/as continuation guard in tail');
    expect(src, contains(r'\?\.'),
        reason: 'null-aware continuation guard in tail');
    expect(src, contains(r'(?!(?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)'),
        reason: 'record/const continuation lookahead in tail');
    expect(src, contains(r'[\[{](?:\s*(?:'),
        reason: 'collection continuation lookahead in tail');
    expect(src, contains(r'\(\(\('),
        reason: 'triple paren literal in tail');
  });
}
