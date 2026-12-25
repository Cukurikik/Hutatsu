import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('backup foreign gate host has no kids leg siklus197', () {
    final src = File(
      'lib/features/backup/backup_screen.dart',
    ).readAsStringSync();
    final start = src.indexOf('CatalogGateContext _foreignGate()');
    final end = src.indexOf('String _foreignImportSubtitle', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isKids'), isFalse); // gate umur dihapus total
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('identityLoaded: identityLoaded'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('isGuest'), isTrue);
    expect(gate.contains('catalogGateForProfile'), isTrue);
    expect(gate.contains('isGuest: isGuest'), isTrue);
  });
}
