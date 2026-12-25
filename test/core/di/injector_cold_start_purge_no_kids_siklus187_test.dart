import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('injector cold start purge host gate has no kids leg siklus187', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('Cold start straight into');
    final end = src.indexOf('Offline manga/novel chapters', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('firstIdentityChecked'), isTrue);
    expect(gate.contains('purgeProfileCaches'), isTrue);
    expect(gate.contains('kidsOrIncognito'), isTrue);
  });
}
