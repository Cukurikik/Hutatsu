import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus99 jarum98: keluarga presence* (12 kunci Discord
// rich-presence) yatim sisa audit l10n siklus98 — audit
// token lib+test di luar generated: 3253 kunci en, 234
// yatim, 12 di antaranya presence* dan nol getter dipakai
// (grep presenceLarge/Small/Image di lib+test luar l10n
// nol). String yatim harus hilang dari 12 arb + generated.
// profileKidsProfile (masih dipakai) dan
// backupIncognitoClosed (fail-closed) tetap utuh 12 arb.
// Fitur discord_presence sendiri tidak disentuh.
void main() {
  test('siklus99 presence* yatim nol arb+generated', () {
    const orphans = [
      'presenceNameShows',
      'presenceDetailsShows',
      'presenceStateShows',
      'presenceSourceApp',
      'presenceSourceTitle',
      'presenceSourceEpisode',
      'presenceLargeImage',
      'presenceSmallImage',
      'presenceImagePoster',
      'presenceImageLogo',
      'presenceImageOff',
      'presenceShowButton',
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
    final enKeys = File('lib/l10n/_en_keys.json').readAsStringSync();
    for (final k in orphans) {
      expect(enKeys.contains(k), isFalse, reason: '_en_keys.json $k');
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
