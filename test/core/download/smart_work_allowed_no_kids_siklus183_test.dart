import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('smart download workAllowed host gate has no kids leg siklus183', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('workAllowed: () {');
    final end = src.indexOf('registerSingleton<SmartDownloadService>', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('AppLifecycleState.resumed'), isTrue);
    expect(gate.contains('isProcessingWindowActive'), isTrue);
  });
}
