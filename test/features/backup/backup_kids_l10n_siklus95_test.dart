import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus95 jarum94: backupKidsClosed yatim — gate umur backup
// sudah dicabut siklus91-94, string Kids ini nol pemakai di
// lib (hanya backup_l10n_test yang menyebutnya), tapi masih
// hidup di 12 arb + generated l10n. String gate umur yatim
// harus hilang; backupIncognitoClosed (fail-closed utuh)
// tetap ada di semua arb.
void main() {
  test('siklus95 backupKidsClosed nol di arb+generated, incognito utuh', () {
    final arbFiles = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.arb'))
        .toList();
    expect(arbFiles, hasLength(12));
    for (final f in arbFiles) {
      final src = f.readAsStringSync();
      expect(src.contains('backupKidsClosed'), isFalse, reason: f.path);
      expect(src.contains('backupIncognitoClosed'), isTrue, reason: f.path);
    }
    final genFiles = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(genFiles, isNotEmpty);
    for (final f in genFiles) {
      expect(f.readAsStringSync().contains('backupKidsClosed'), isFalse,
          reason: f.path);
    }
  });
}
