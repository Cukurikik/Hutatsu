import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus123: 8 kunci yatim arb5/12 (ar/en/id/pt/tr)
// episodeAirsIn/nothingOnSource/openInBrowserSubtitle/
// pickTheRightTitle/searchMovesToHomeInZMode/
// streamingServicesSubtitle/zModeExperimental/
// zModeSubtitle — hitung ulang en3077 yatim56 token
// repo luar arb/generated/_en_keys/untranslated
// ui_strings ikut, probe kata-persis nol 8/8.
// Keluarga 12arb tracker/auth/sync/source/repo/
// extension dihindari STOP EXTENSION + disjoint RB1.
// Kunci yang masih dipakai (settingsAppFace,
// profileKidsProfile, backupIncognitoClosed) utuh.
void main() {
  test('siklus123 yatim arb5 nol arb+generated', () {
    const orphans = [
      'episodeAirsIn',
      'nothingOnSource',
      'openInBrowserSubtitle',
      'pickTheRightTitle',
      'searchMovesToHomeInZMode',
      'streamingServicesSubtitle',
      'zModeExperimental',
      'zModeSubtitle',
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
