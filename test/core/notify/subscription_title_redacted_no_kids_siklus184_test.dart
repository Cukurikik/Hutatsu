import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('subscription title redacted host gate has no kids leg siklus184', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('Generic Lock Screen title');
    final end = src.indexOf('digestPolicy', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('nsfwSources'), isTrue);
    expect(gate.contains('adultMetadata'), isTrue);
    expect(gate.contains('showNsfwAniyomi'), isTrue);
    expect(gate.contains('posterAdultBadge'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('iosBgTitleRedacted'), isTrue);
    expect(gate.contains('sourceProvenSafe'), isTrue);
    expect(gate.contains('iosKnownSafeSourceIds'), isTrue);
  });
}
