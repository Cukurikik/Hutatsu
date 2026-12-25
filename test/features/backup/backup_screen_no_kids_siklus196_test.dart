import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('backup screen host gate has no kids leg siklus196', () {
    final src = File(
      'lib/features/backup/backup_screen.dart',
    ).readAsStringSync();
    final start = src.indexOf('EncryptedBackupContext _gateContext');
    final end = src.indexOf('String? _gateRefusal()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isKids'), isFalse); // gate umur dihapus total
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('identityLoaded: loaded'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('incognito:'), isTrue);
    expect(gate.contains('userConfirmed:'), isTrue);
  });
}
