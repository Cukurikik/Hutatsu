import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/settings/settings_search_index.dart';
import 'package:hutatsu/l10n/app_localizations_en.dart';
import 'package:hutatsu/l10n/app_localizations_fr.dart';
import 'package:hutatsu/l10n/app_localizations_id.dart';
import 'package:hutatsu/l10n/app_localizations_ja.dart';

void main() {
  const keys = [
    'themeAndColour',
    'backgroundColour',
    'backgroundColourSubtitle',
    'adaptiveColour',
    'adaptiveColourSubtitle',
    'posterAccent',
    'posterAccentSubtitle',
    'titleArtwork',
    'titleArtworkSubtitle',
    'appFont',
    'appFontSubtitle',
    'behaviour',
    'reverseEpisodeListAlwaysOn',
    'reverseEpisodeListSubtitle',
    'hapticFeedback',
    'hapticFeedbackSubtitle',
    'turnOffPureBlackBackgroundFirst',
    'backgroundColourPreview',
    'colourRed',
    'colourMagenta',
    'colourMuted',
    'colourMax',
    'systemDefaultFontSubtitle',
    'fontPreviewSubtitle',
    'downloadsOnFirstUse',
    'fontDownloadFailed',
    'accentCoral',
    'accentCrimson',
  ];

  test('appearance strings exist in every shipped locale', () {
    final files = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'app_[A-Za-z_]+\.arb$').hasMatch(f.path))
        .toList();
    expect(files, hasLength(12));
    for (final file in files) {
      final arb = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in keys) {
        expect(arb[key], isA<String>(), reason: '${file.path}: $key');
        expect((arb[key] as String).trim(), isNotEmpty,
            reason: '${file.path}: $key');
      }
      expect(arb['backgroundColourPreview'], contains('{hueName}'));
    }
  });

  test('appearance labels resolve in Indonesian and Japanese', () {
    expect(AppLocalizationsId().hapticFeedback, 'Umpan balik haptik');
    expect(AppLocalizationsId().backgroundColour, 'Warna latar');
    expect(AppLocalizationsJa().appFont, 'アプリフォント');
    expect(AppLocalizationsJa().backgroundColourPreview('赤'), '赤 · プレビュー');
  });

  test('appearance screen no longer hardcodes its main labels', () {
    final source =
        File('lib/features/settings/appearance_screen.dart').readAsStringSync();
    for (final label in [
      "'Theme & colour'",
      "'Background colour'",
      "'Adaptive colour'",
      "'Title artwork'",
      "'App font'",
      "'Behaviour'",
      "'Reverse episode list always on'",
      "'Haptic feedback'",
      "'Turn off Pure black background first'",
    ]) {
      expect(source, isNot(contains(label)), reason: label);
    }
  });

  test('new appearance settings are searchable in active language', () {
    final en = AppLocalizationsEn();
    final fr = AppLocalizationsFr();
    Iterable<String> hits(String q) => settingsLeaves
        .where((l) => l.matches(q, en))
        .map((l) => l.title(en));
    expect(hits('haptic'), contains('Haptic feedback'));
    expect(hits('font'), contains('App font'));
    expect(hits('background'), contains('Background colour'));
    expect(hits('newest'), contains('Reverse episode list always on'));
    final adaptive = settingsLeaves.firstWhere(
      (l) => l.title(en) == 'Adaptive colour',
    );
    expect(adaptive.title(fr), isNot('Adaptive colour'));
    expect(adaptive.matches(adaptive.title(fr).toLowerCase(), fr), isTrue);
  });
}
