import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('remote title redacted host gate has no kids leg siklus182', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('remoteTitleRedacted = ()');
    final end = src.indexOf('IncognitoMode.notifier', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('nsfwSources'), isTrue);
    expect(gate.contains('adultMetadata'), isTrue);
    expect(gate.contains('showNsfwAniyomi'), isTrue);
  });
}
