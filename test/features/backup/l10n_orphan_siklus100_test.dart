import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus100 jarum99: 12 kunci playerInfo* yatim sisa audit
// l10n siklus99 (playerInfo 12) — grep tiap kunci di
// lib+test .dart luar generated nol, tapi kunci masih ada
// di 12 arb + _en_keys.json + generated. Keluarga
// playerInfo yang masih dipakai (playerInfoSource,
// playerInfoOverlay, playerInfoOff, playerInfoFieldsCount)
// dan profileKidsProfile + backupIncognitoClosed tetap
// utuh 12 arb.
void main() {
  test('siklus100 playerInfo* yatim nol arb+generated', () {
    const orphans = [
      'playerInfoResolution',
      'playerInfoQuality',
      'playerInfoVideoCodec',
      'playerInfoAudioCodec',
      'playerInfoFrameRate',
      'playerInfoVideoBitrate',
      'playerInfoBuffer',
      'playerInfoDroppedFrames',
      'playerInfoSpeed',
      'playerInfoAudioTrack',
      'playerInfoSubtitleTrack',
      'playerInfoAudioBoost',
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
      expect(src.contains('"playerInfoSource"'), isTrue, reason: f.path);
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
