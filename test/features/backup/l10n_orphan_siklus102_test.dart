import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus102 jarum101: 11 kunci yatim berikutnya dari 199
// yatim terhitung ulang siklus101 — keluarga presence
// (discordSubtitle 12 arb, discordActivityStatus arb en
// saja) + subtitle/settings yatim; grep kata persis tiap
// kunci di lib+test .dart luar generated nol sebelum pin,
// tapi kunci masih ada di arb + _en_keys.json + generated.
// Keluarga yang masih dipakai (discordOnlineStatus,
// presenceOnline, profileKidsProfile,
// backupIncognitoClosed) tetap utuh (presence utuh di arb en, belum diterjemahkan); gate umur
// nol kembali, kunci kids/adult yang masih dipakai tidak
// disentuh.
void main() {
  test('siklus102 presence/subtitle yatim nol arb+generated', () {
    const orphans = [
      'discordSubtitle',
      'discordActivityStatus',
      'settingsSectionAccount',
      'settingsSectionAccountSummary',
      'appearanceSubtitle',
      'searchLayoutSubtitle',
      'batchDownloadStyleSubtitle',
      'signInSubtitleTv',
      'searchingEllipsis',
      'logsShareSubject',
      'communityChat',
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
      if (f.path.endsWith('app_en.arb')) {
        expect(src.contains('"discordOnlineStatus"'), isTrue, reason: f.path);
        expect(src.contains('"presenceOnline"'), isTrue, reason: f.path);
      }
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
