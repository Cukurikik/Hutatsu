import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('injector log privacy host gate has no kids leg siklus189', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('void syncLogPrivacyGate()');
    final end = src.indexOf('void syncFirebaseGates()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('LogPrivacyMode.incognito'), isTrue);
    expect(gate.contains('LogPrivacyMode.normal'), isTrue);
  });
}
