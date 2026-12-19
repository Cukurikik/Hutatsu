import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// Settings hub labels: every entry title/subtitle that used to be
/// hardcoded English must resolve in all 12 app languages, so the
/// Settings hub (and the destination screens sharing its titles)
/// never leaks English to a non-English user.
const _newKeys = [
  'settingsProfiles',
  'settingsWatchingAs',
  'settingsSignInToSync',
  'settingsTvRemoteControlSubtitle',
  'settingsTvRemoteConnectSubtitle',
  'settingsLinkService',
  'settingsTrackersConnected',
  'settingsSourcePriority',
  'settingsSourcePrioritySubtitle',
  'settingsThemeColour',
  'settingsThemeColourSubtitle',
  'settingsAppFace',
  'settingsAppFaceSubtitle',
  'settingsPosterCards',
  'settingsPosterCardsSubtitle',
  'settingsHomeRowsSubtitle',
  'settingsSearchStyle',
  'settingsSearchStyleSubtitle',
  'settingsSearchStyleNew',
  'settingsSearchLayoutSubtitle',
  'settingsBatchDownloadStyleSubtitle',
  'settingsHomeBanner',
  'settingsHomeBannerBlurb',
  'settingsHutatsuLogs',
];

List<String> _labels(AppLocalizations l10n) => [
      l10n.settingsProfiles,
      l10n.settingsWatchingAs('Home'),
      l10n.settingsSignInToSync,
      l10n.settingsTvRemoteControlSubtitle,
      l10n.settingsTvRemoteConnectSubtitle,
      l10n.settingsLinkService,
      l10n.settingsTrackersConnected(1),
      l10n.settingsTrackersConnected(3),
      l10n.settingsSourcePriority,
      l10n.settingsSourcePrioritySubtitle,
      l10n.settingsThemeColour,
      l10n.settingsThemeColourSubtitle,
      l10n.settingsAppFace,
      l10n.settingsAppFaceSubtitle,
      l10n.settingsPosterCards,
      l10n.settingsPosterCardsSubtitle,
      l10n.settingsHomeRowsSubtitle,
      l10n.settingsSearchStyle,
      l10n.settingsSearchStyleSubtitle,
      l10n.settingsSearchStyleNew,
      l10n.settingsSearchLayoutSubtitle,
      l10n.settingsBatchDownloadStyleSubtitle,
      l10n.settingsHomeBanner,
      l10n.settingsHomeBannerBlurb,
      l10n.settingsHutatsuLogs,
    ];

void main() {
  test('new settings-hub keys exist in exactly 12 ARB files', () {
    final files = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'app_[^.]+\.arb$').hasMatch(f.path))
        .toList();
    expect(files, hasLength(12));
    for (final file in files) {
      final arb =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in _newKeys) {
        final value = arb[key];
        expect(value, isA<String>(), reason: '${file.path} missing $key');
        expect((value as String).trim().isNotEmpty, isTrue,
            reason: '${file.path} $key empty');
      }
    }
  });

  test('every settings-hub label is non-empty in every locale', () {
    expect(AppLocalizations.supportedLocales, hasLength(12));
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      for (final label in _labels(l10n)) {
        expect(label.trim(), isNotEmpty, reason: '$locale');
        expect(label, isNot(contains('{name}')), reason: '$locale');
        expect(label, isNot(contains('{count}')), reason: '$locale');
      }
    }
  });

  test('Japanese and Arabic labels are not the English wording', () {
    final en = _labels(lookupAppLocalizations(const Locale('en')));
    for (final locale in [const Locale('ja'), const Locale('ar')]) {
      final labels = _labels(lookupAppLocalizations(locale));
      for (var i = 0; i < labels.length; i++) {
        expect(labels[i], isNot(en[i]), reason: '$locale index $i');
      }
    }
  });

  test('English wording and plurals stay exactly as before', () {
    final en = lookupAppLocalizations(const Locale('en'));
    expect(en.settingsProfiles, 'Profiles');
    expect(en.settingsWatchingAs('Home'), 'Watching as Home');
    expect(en.settingsSignInToSync, 'Sign in to sync');
    expect(en.settingsTrackersConnected(1), '1 tracker connected');
    expect(en.settingsTrackersConnected(3), '3 trackers connected');
    expect(en.settingsSourcePriority, 'Source Priority');
    expect(en.settingsThemeColour, 'Theme & colour');
    expect(en.settingsAppFace, 'Icon, splash & banner');
    expect(en.settingsPosterCards, 'Poster cards');
    expect(en.settingsSearchStyle, 'Search style');
    expect(en.settingsHutatsuLogs, 'Hutatsu logs');
    final id = lookupAppLocalizations(const Locale('id'));
    expect(id.settingsTrackersConnected(1), '1 pelacak terhubung');
    expect(id.settingsTrackersConnected(3), '3 pelacak terhubung');
  });
}
