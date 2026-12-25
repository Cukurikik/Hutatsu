import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('subscription checker ios host gate has no kids leg siklus181', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('registerSingleton<SubscriptionChecker>');
    final end = src.indexOf('Generic Lock Screen title', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('iosBgSubscriptionAllowed'), isTrue);
  });
}
