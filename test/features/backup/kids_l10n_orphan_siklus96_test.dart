import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus96 jarum95: enam string gate umur yatim berikutnya —
// modeIndicatorKids/modeKids/modeKidsActive/parentalKidsProfile/
// profileKidsDisclaimer/profileKidsSubtitle nol pemakai di lib
// di luar generated l10n dan nol disebut test lain, tapi masih
// hidup di 12 arb + generated. Gate umur sudah dicabut total;
// string yatimnya harus hilang. profileKidsProfile (masih
// dipakai) dan backupIncognitoClosed (fail-closed) tetap utuh.
void main() {
  test('siklus96 enam string Kids yatim nol arb+generated, utuh lain', () {
    const orphans = [
      'modeIndicatorKids',
      'modeKids',
      'modeKidsActive',
      'parentalKidsProfile',
      'profileKidsDisclaimer',
      'profileKidsSubtitle',
    ];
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
    expect(genFiles, isNotEmpty);
    for (final f in genFiles) {
      final src = f.readAsStringSync();
      for (final k in orphans) {
        expect(src.contains(k), isFalse, reason: '${f.path} $k');
      }
    }
  });
}
