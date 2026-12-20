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
    'posterCardsTitle',
    'posterCardsSubtitle',
    'posterCardShape',
    'posterCardPortrait',
    'posterCardLandscape',
    'posterCardLandscapeNote',
    'posterCardSizeSection',
    'posterPortraitCardSize',
    'posterLandscapeCardSize',
    'posterCardSizeNote',
    'posterCardTitleSection',
    'posterTitlePlacement',
    'posterTitlePlacementAutomatic',
    'posterTitlePlacementInside',
    'posterTitlePlacementBelow',
    'posterCardTitleArtwork',
    'posterCardTitleArtworkSubtitle',
    'posterCardLabels',
    'posterSourceReportedSubtitle',
    'posterSubDubBadge',
    'posterScoreBadgeSubtitle',
    'posterGenreBadgeSubtitle',
    'posterGenreLandscapeOnlySubtitle',
    'posterAdultBadge',
    'posterAdultBadgeSubtitle',
    'posterWatchProgressBadge',
    'posterWatchProgressBadgeSubtitle',
    'posterCardSizeSmall',
    'posterCardSizeLarge',
  ];

  test('poster card strings exist in every shipped locale', () {
    final files = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'app_[A-Za-z_]+\.arb$').hasMatch(f.path))
        .toList();
    expect(files, hasLength(12));
    for (final file in files) {
      final arb =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in keys) {
        expect(arb[key], isA<String>(), reason: '${file.path}: $key');
        expect(
          (arb[key] as String).trim(),
          isNotEmpty,
          reason: '${file.path}: $key',
        );
      }
    }
  });

  test('poster card labels resolve in Indonesian and Japanese', () {
    expect(AppLocalizationsId().posterCardsTitle, 'Kartu poster');
    expect(AppLocalizationsId().posterTitlePlacement, 'Posisi judul');
    expect(AppLocalizationsJa().posterCardsTitle, 'ポスターカード');
    expect(AppLocalizationsJa().posterWatchProgressBadge, '視聴進捗');
  });

  test('poster card screen no longer hardcodes its main labels', () {
    final source = File(
      'lib/features/settings/poster_card_settings_screen.dart',
    ).readAsStringSync();
    for (final label in [
      "'Poster cards'",
      "'Preview'",
      "'Shape'",
      "'Portrait'",
      "'Landscape'",
      "'Portrait card size'",
      "'Landscape card size'",
      "'Title placement'",
      "'Automatic'",
      "'Inside image'",
      "'Below image'",
      "'Title artwork'",
      "'Labels'",
      "'Sub / dub'",
      "'18+ rating'",
      "'Watch progress'",
      "'Small'",
      "'Large'",
    ]) {
      expect(source, isNot(contains(label)), reason: label);
    }
  });

  test('poster card settings are searchable in active language', () {
    final en = AppLocalizationsEn();
    final fr = AppLocalizationsFr();
    final leaves = settingsLeaves
        .where((l) => l.parentId == LeafParent.posterCards)
        .toList();
    expect(leaves, hasLength(14));
    Iterable<String> hits(String q) =>
        leaves.where((l) => l.matches(q, en)).map((l) => l.title(en));
    expect(hits('placement'), contains('Title placement'));
    expect(hits('rpdb'), contains('Custom Poster Source'));
    expect(hits('18'), contains('18+ rating'));
    final placement = leaves.firstWhere(
      (l) => l.title(en) == 'Title placement',
    );
    expect(placement.title(fr), isNot('Title placement'));
    expect(placement.matches(placement.title(fr).toLowerCase(), fr), isTrue);
  });
}
