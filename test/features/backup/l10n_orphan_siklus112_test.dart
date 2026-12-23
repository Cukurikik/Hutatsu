import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus112: 6 kunci yatim berikutnya (hitung ulang
// en3147 yatim107 token repo luar arb/generated/_en_keys nol)
// — keluarga spoiler/offline/crash orDivider/
// spoilerHiddenTapToReveal/spoilerShieldReveal/modeOffline/
// modeOfflineActive/crashReportsBody, non-extension
// (STOP EXTENSION). Kunci yang masih dipakai
// (settingsAppFace, profileKidsProfile,
// backupIncognitoClosed) tetap utuh.
void main() {
  test('siklus112 spoiler/offline/crash yatim nol arb+generated', () {
    const orphans = [
      'orDivider',
      'spoilerHiddenTapToReveal',
      'spoilerShieldReveal',
      'modeOffline',
      'modeOfflineActive',
      'crashReportsBody',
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
