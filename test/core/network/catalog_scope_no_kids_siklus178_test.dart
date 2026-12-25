import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catalog http cache host scope gate has no kids leg siklus178', () {
    final src = File('lib/core/di/injector.dart').readAsStringSync();
    final start = src.indexOf('String? catalogScope()');
    final end = src.indexOf('final catalogCache = CatalogHttpCache');
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('torrentIdentity'), isTrue);
  });
}
