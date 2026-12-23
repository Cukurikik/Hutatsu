import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus104 jarum103: 9 kunci yatim berikutnya dari 176
// yatim terhitung ulang siklus103 — keluarga buffer
// (bufferSize*/bufferLength* 7 kunci 12 arb +
// customBufferSummaryOn/Off arb en + _en_keys saja);
// grep token persis tiap kunci di lib+test .dart luar
// generated app_localizations nol sebelum pin
// (ui_strings.dart ikut dihitung), tapi kunci masih ada
// di arb/generated. Kunci yang masih dipakai
// (settingsAppFace, profileKidsProfile,
// backupIncognitoClosed) tetap utuh; gate umur nol
// kembali.
void main() {
  test('siklus104 buffer yatim nol arb+generated', () {
    const orphans = [
      'bufferSizeLow',
      'bufferSizeDefault',
      'bufferSizeHigh',
      'bufferLengthLow',
      'bufferLengthDefault',
      'bufferLengthHigh',
      'bufferLengthMax',
      'customBufferSummaryOn',
      'customBufferSummaryOff',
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
