import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus125: monthView/weekView yatim basi ekstra-vs-en
// di 7 arb (de/es/fr/it/ja/zh/zh_TW), nol di en, probe
// kata-persis luar arb/generated hanya baseline parity.
// Yatim en tersisa keluarga tracker/auth/sync/discord
// RB1 + source/repo/extension STOP EXTENSION dihindari.
void main() {
  test('siklus125 monthView/weekView nol arb+baseline', () {
    const orphans = ['monthView', 'weekView'];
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
        expect(src.contains('"@$k"'), isFalse, reason: '${f.path} @$k');
      }
      expect(src.contains('"settingsAppFace"'), isTrue, reason: f.path);
      expect(src.contains('"playNow"'), isTrue, reason: f.path);
    }
    final baseline =
        File('tool/arb_parity_baseline.json').readAsStringSync();
    for (final k in orphans) {
      expect(baseline.contains('"$k"'), isFalse, reason: 'baseline $k');
    }
  });
}
