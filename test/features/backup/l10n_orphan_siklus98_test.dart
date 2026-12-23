import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus98 jarum97: keluarga parentalControls* (47 kunci,
// gate umur/PIN/whitelist) yatim sisa audit l10n siklus97
// — audit token lib+test di luar generated: 3300 kunci en,
// 280 yatim, 47 di antaranya parental* dan nol getter
// dipakai. Gate umur sudah dicabut total perintah owner,
// string yatimnya harus hilang dari 12 arb + generated.
// profileKidsProfile (masih dipakai) dan
// backupIncognitoClosed (fail-closed) tetap utuh 12 arb.
// ParentalGuideService (peringatan konten) bukan gate
// umur dan tidak disentuh.
void main() {
  test('siklus98 parental* yatim nol arb+generated', () {
    const orphans = [
      'parentalControlsTitle',
      'parentalControlsSubtitle',
      'parentalControlsBlurb',
      'parentalAdminBlocked',
      'parentalNoPinWarning',
      'parentalDailyLimit',
      'parentalDailyLimitHint',
      'parentalMinutesPerDay',
      'parentalNoLimit',
      'parentalRemoveLimit',
      'parentalWindow',
      'parentalWindowHint',
      'parentalWindowStart',
      'parentalWindowEnd',
      'parentalWindowAnyTime',
      'parentalRemoveWindow',
      'parentalWhitelist',
      'parentalWhitelistSubtitle',
      'parentalWhitelistTitles',
      'parentalWhitelistSources',
      'parentalAgeGate',
      'parentalNoAgeGate',
      'parentalAgeAll',
      'parentalAgeUpTo',
      'parentalBlockDownloads',
      'parentalBlockExtensions',
      'parentalReport',
      'parentalReportSubtitle',
      'parentalReportEmpty',
      'parentalReportSessions',
      'parentalReportBlocked',
      'parentalPin',
      'parentalPinSet',
      'parentalPinChange',
      'parentalPinEnter',
      'parentalPinUnlock',
      'parentalPinRequired',
      'parentalPinFormat',
      'parentalPinLocked',
      'parentalInvalidValue',
      'parentalReasonIdentity',
      'parentalReasonWindow',
      'parentalReasonDailyLimit',
      'parentalReasonAgeGate',
      'parentalReasonWhitelist',
      'parentalReasonDownloads',
      'parentalReasonExtensions',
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
    final genFiles = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    final enKeys = File('lib/l10n/_en_keys.json').readAsStringSync();
    for (final k in orphans) {
      expect(enKeys.contains(k), isFalse, reason: '_en_keys.json $k');
    }
    expect(genFiles, isNotEmpty);
    for (final f in genFiles) {
      final src = f.readAsStringSync();
      for (final k in orphans) {
        expect(src.contains(k), isFalse, reason: '${f.path} $k');
      }
    }
  });
}
