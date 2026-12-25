import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('metered scope host has no kids leg siklus200', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('MeteredDownloadGuard(');
    final end = src.indexOf('prefs: ()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isKids: !store.isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('identityKnown: store.isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('ownerKey'), isTrue);
    expect(gate.contains('dataProfileId'), isTrue);
  });
}
