import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('title prefs host gate has no kids leg siklus180', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('registerSingleton<TitlePrefsStore>');
    final end = src.indexOf('HomeCache.init', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('trackMemoryAllowed'), isTrue);
  });
}
