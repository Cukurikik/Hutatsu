// RB4 siklus72 (jarum71): scanner signed/spaced numeric,
// const/generic collection, raw string, comment-before-
// literal meta-gate; named constants declared boundary
// (tearoff-identical, stay flagged), name-boundary pins.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner siklus72 block pins jarum71 forms', () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus72');
    expect(start, isNonNegative,
        reason: 'siklus72 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'($name: - 1)',
      r'($name: +1)',
      r'($name: .5)',
      r'($name: const [])',
      r'($name: <int>[])',
      r"($name: r'raw')",
      r'($name: /*c*/ null)',
      r'($name:/*c*/handler)',
      r'($name: SomeEnum.value)',
      r'($name: double.infinity)',
      r'(x_$name: handler)',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(
      src,
      contains(r'[+-](?:\s*[+-])*\s*(?:\d(?:\w|\.(?!\.))*|\.\d(?:\w|\.(?!\.))*)'),
      reason: 'signed/spaced numeric in regex tail',
    );
    expect(
      src,
      contains(r'(?:const\s+)?(?:<(?:[^<>]|<[^<>]*>)*>)?'),
      reason: 'const/generic collection in regex tail',
    );
    expect(
      src,
      contains(r'//[^\n]*\n'),
      reason: 'line comment before literal in regex tail',
    );
  });
}
