import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus122: 2 kunci yatim tts en-saja (hitung ulang
// en3079 yatim55 total, 45 di 12 arb tracker/auth/
// sync/source/repo/extension dihindari STOP
// EXTENSION + disjoint RB1, 8 di 5 arb, token repo
// luar arb/generated/_en_keys/untranslated
// ui_strings ikut, probe kata-persis nol). Kunci
// yang masih dipakai (settingsAppFace,
// profileKidsProfile, backupIncognitoClosed)
// tetap utuh. _en_keys.json residual jujur: regen
// tool/gen_l10n.py dilarang, nol pemakai runtime.
void main() {
  test('siklus122 tts yatim nol app_en.arb+generated', () {
    const orphans = ['ttsNames', 'ttsReader'];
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
      expect(src.contains('"profileKidsProfile"'), isTrue, reason: f.path);
      expect(src.contains('"backupIncognitoClosed"'), isTrue, reason: f.path);
    }
    final genFiles = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => f.path.contains('app_localizations'))
        .toList();
    expect(genFiles, isNotEmpty);
    for (final f in genFiles) {
      final src = f.readAsStringSync();
      for (final k in orphans) {
        expect(
          RegExp('\\b$k\\b').hasMatch(src),
          isFalse,
          reason: '${f.path} $k',
        );
      }
    }
  });
}
