import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus121: 6 kunci yatim watch/player en-saja
// (hitung ulang en3085 yatim61 total, 45 di 12 arb
// token repo luar arb/generated/_en_keys/
// untranslated, ui_strings ikut, probe kata-persis
// nol; sisa 45 tracker/auth/sync/source/repo/
// extension dihindari STOP EXTENSION + disjoint
// RB1 tracker/auth/sync). Kunci yang masih dipakai
// (settingsAppFace, profileKidsProfile,
// backupIncognitoClosed) tetap utuh.
void main() {
  test('siklus121 watch/player yatim nol arb+generated', () {
    const orphans = [
      'openEpisodesIn',
      'openingLayoutWatchPage',
      'watchUpNext',
      'watchAllEpisodes',
      'androidPlayerCache',
      'androidPlayerCacheSummary',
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
        expect(src.contains('"@$k"'), isFalse, reason: '${f.path} @$k');
      }
      expect(src.contains('"settingsAppFace"'), isTrue, reason: f.path);
      expect(src.contains('"profileKidsProfile"'), isTrue, reason: f.path);
      expect(src.contains('"backupIncognitoClosed"'), isTrue, reason: f.path);
    }
    final enKeys = File('lib/l10n/_en_keys.json').readAsStringSync();
    for (final k in orphans) {
      expect(enKeys.contains('"$k"'), isFalse, reason: '_en_keys.json $k');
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
