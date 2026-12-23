import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus97 jarum96: dua string yatim sisa siklus96 —
// adultOnly (hanya 5 arb: ar/en/id/pt/tr, label umur)
// dan saveABackupFileToYourDownloadsFolder (12 arb)
// nol getter l10n dipakai di lib/test di luar generated,
// tapi masih hidup di arb + generated. Gate umur sudah
// dicabut total, string yatimnya harus hilang.
// profileKidsProfile (masih dipakai) dan
// backupIncognitoClosed (fail-closed) tetap utuh 12 arb.
void main() {
  test('siklus97 adultOnly+saveABackup yatim nol arb+generated', () {
    const orphans = ['adultOnly', 'saveABackupFileToYourDownloadsFolder'];
    final arbFiles = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.arb'))
        .toList();
    expect(arbFiles, hasLength(12));
    for (final f in arbFiles) {
      final src = f.readAsStringSync();
      for (final k in orphans) {
        expect(src.contains('"$k"'), isFalse, reason: '${f.path} $k');
      }
      expect(src.contains('"profileKidsProfile"'), isTrue, reason: f.path);
      expect(src.contains('"backupIncognitoClosed"'), isTrue, reason: f.path);
    }
    final genFiles = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    final enKeys = File('lib/l10n/_en_keys.json').readAsStringSync();
    for (final k in orphans) {
      expect(enKeys.contains(k), isFalse, reason: '_en_keys.json $k');
    }
    expect(genFiles, isNotEmpty);
    for (final f in genFiles) {
      final src = f.readAsStringSync();
      for (final k in orphans) {
        expect(src.contains(k), isFalse, reason: '${f.path} $k');
      }
    }
  });
}
