import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('plugins screen host gate has no kids leg siklus193', () {
    final src = File(
      'lib/features/plugins/plugins_screen.dart',
    ).readAsStringSync();
    final start = src.indexOf('PluginSurfaceGateContext _resolveContext()');
    final end = src.indexOf('IconData _iconFor', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isKids: false'), isTrue);
    expect(gate.contains('identityLoaded: false'), isTrue);
    expect(gate.contains('isKids: true'), isTrue);
    expect(gate.contains('incognito: true'), isTrue);
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
  });
}
