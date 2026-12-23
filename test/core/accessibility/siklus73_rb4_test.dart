// RB4 siklus73 (jarum73): scanner literal-whole-value
// meta-gate -- parenthesized/record/unit/symbol/const-
// record/unary literal innocent, literal continuation
// (??/ternary/comparison/logical) flagged, paren handler
// and empty-param closure stay flagged.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus73 block pins jarum73 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus73');
    expect(start, isNonNegative,
        reason: 'siklus73 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: (null))',
      r'($name: ((true)))',
      r'($name: (1, 2))',
      r'($name: ())',
      r'($name: #sym)',
      r'($name: const (1, 2))',
      r'($name: !false)',
      r'($name: - -1)',
      r'($name: /* /*x*/ */ null)',
      r'($name: (handler))',
      r'($name: () => handler())',
      r'($name: null ?? handler)',
      r'($name: true ? handler : null)',
      r'($name: null == x ? handler : null)',
      r'($name: (true) ? handler : null)',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(
      src,
      contains(r'(?:null|true|false)\b(?!\s*(?:\?\?|\?(?![.\[])'),
      reason: 'keyword literal continuation guard in tail',
    );
    expect(
      src,
      contains(r'[+-](?:\s*[+-])*\s*(?:\d(?:\w|\.(?!\.))*|\.\d(?:\w|\.(?!\.))*)'),
      reason: 'repeated-sign numeric in regex tail',
    );
    expect(
      src,
      contains(r'#\w+(?![\w])\s*(?!\s*(?:\?\?'),
      reason: 'symbol literal guard in regex tail',
    );
    expect(
      src,
      contains(r'\(\s*\)(?!\s*=>)'),
      reason: 'unit literal not closure in regex tail',
    );
    expect(
      src,
      contains(r'const\s+\('),
      reason: 'const record in regex tail',
    );
  });
}
