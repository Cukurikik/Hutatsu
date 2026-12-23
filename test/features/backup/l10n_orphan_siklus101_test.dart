import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus101 jarum100: 11 kunci shader* yatim sisa audit
// l10n siklus100 (210 yatim terhitung ulang) — grep kata
// persis tiap kunci di lib+test .dart luar generated nol,
// tapi kunci masih ada di 12 arb + _en_keys.json +
// generated. Keluarga shader yang masih dipakai
// (shaderOff, shaderTierMidLight, shaderTierHighHeavy di
// ui_strings.dart) dan profileKidsProfile +
// backupIncognitoClosed tetap utuh 12 arb.
void main() {
  test('siklus101 shader* yatim nol arb+generated', () {
    const orphans = [
      'shaderOffDesc',
      'shaderSharpen',
      'shaderSharpenDesc',
      'shaderDeblur',
      'shaderDeblurDesc',
      'shaderDenoise',
      'shaderDenoiseDesc',
      'shaderTierHigh',
      'shaderTierHighDesc',
      'shaderTierMid',
      'shaderTierMidDesc',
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
      expect(src.contains('"shaderOff"'), isTrue, reason: f.path);
      expect(src.contains('"shaderTierMidLight"'), isTrue, reason: f.path);
      expect(src.contains('"shaderTierHighHeavy"'), isTrue, reason: f.path);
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
