import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('injector home cache scope host gate has no kids leg siklus190', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('HomeCache.setScopeProvider');
    final end = src.indexOf('await PlaybackPrefs.init();', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('ownerKey'), isTrue);
    expect(gate.contains('dataProfileId'), isTrue);
  });
}
