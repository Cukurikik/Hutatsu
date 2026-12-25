import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus124: echoHiddenNsfwCount yatim ber-@metadata
// 12arb, hitung ulang en3069 yatim48 token repo utuh
// (playNow dipakai Kotlin, joinTheServer di
// tool/gen_l10n.py — keduanya utuh), probe kata-persis
// nol. Keluarga tracker/auth/sync/discord RB1 +
// source/repo/extension STOP EXTENSION dihindari.
void main() {
  test('siklus124 yatim echoHiddenNsfwCount nol arb+generated', () {
    const orphans = ['echoHiddenNsfwCount'];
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
      expect(src.contains('"joinTheServer"'), isTrue, reason: f.path);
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
