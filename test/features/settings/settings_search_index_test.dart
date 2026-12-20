import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/settings/settings_search_index.dart';
import 'package:hutatsu/l10n/app_localizations_en.dart';
import 'package:hutatsu/l10n/app_localizations_fr.dart';

/// Settings pages render their rows inline, so nothing links a new toggle to
/// the search index automatically. This reads the sources and fails when a
/// rendered setting isn't indexed — otherwise the index silently rots and the
/// setting becomes unfindable, which is the bug this feature exists to fix.
///
/// Since the l10n migration the rows read `title: l10n.someKey`, so we resolve
/// each key through `app_en.arb` and compare against the leaves resolved in
/// English. Matching on the English *value* rather than the key keeps the index
/// free of duplicated key names.
final _titleKey = RegExp(r'\btitle: (?:l10n|sheetL10n|context\.l10n)\.(\w+)');

/// Sub-page → the [LeafParent] whose row opens it.
const _pages = {
  'lib/features/settings/settings_playback.dart': LeafParent.playback,
  'lib/features/settings/reader_settings_screen.dart': LeafParent.reader,
  'lib/features/settings/appearance_screen.dart': LeafParent.appearance,
  'lib/features/settings/accessibility_screen.dart':
      LeafParent.accessibility,
  'lib/features/settings/poster_card_settings_screen.dart':
      LeafParent.posterCards,
  'lib/features/settings/settings_privacy.dart': LeafParent.privacy,
  'lib/features/settings/settings_storage.dart': LeafParent.storage,
  'lib/features/downloads/download_location_screen.dart': LeafParent.downloads,
  'lib/features/settings/plugin_settings_screen.dart': LeafParent.plugins,
  'lib/features/settings/data_saver_settings_screen.dart':
      LeafParent.dataSaver,
};

void main() {
  final en = AppLocalizationsEn();
  final arb =
      jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync())
          as Map<String, dynamic>;

  group('settings search index', () {
    test('covers every setting its sub-pages render', () {
      final missing = <String>[];
      for (final entry in _pages.entries) {
        final file = File(entry.key);
        expect(file.existsSync(), isTrue, reason: '${entry.key} moved');
        final indexed = settingsLeaves
            .where((l) => l.parentId == entry.value)
            .map((l) => l.title(en))
            .toSet();
        for (final m in _titleKey.allMatches(file.readAsStringSync())) {
          final key = m.group(1)!;
          final english = arb[key] as String?;
          if (english == null) continue; // not a title string we can resolve
          if (!indexed.contains(english)) {
            missing.add('${entry.value}: $key ("$english")');
          }
        }
      }
      expect(
        missing,
        isEmpty,
        reason:
            'Add these to settingsLeaves in settings_search_index.dart, or '
            'they cannot be found from "Search settings":\n  '
            '${missing.join('\n  ')}',
      );
    });

    test('every leaf names a real category, and resolves to a title', () {
      const known = {
        LeafParent.playback,
        LeafParent.reader,
        LeafParent.appearance,
        LeafParent.posterCards,
        LeafParent.privacy,
        LeafParent.storage,
        LeafParent.downloads,
        LeafParent.dataSaver,
        LeafParent.plugins,
        LeafParent.accessibility,
      };
      for (final l in settingsLeaves) {
        expect(known, contains(l.parentId));
        expect(l.title(en).trim(), isNotEmpty);
      }
    });

    // The two reports that started this: "autoplay" only found the Playback
    // folder, and "anime4k" found nothing at all.
    test('finds the settings that used to be unreachable', () {
      Iterable<String> hits(String q) => settingsLeaves
          .where((l) => l.matches(q, en))
          .map((l) => l.title(en));

      expect(hits('autoplay'), contains('Autoplay next episode'));
      expect(hits('autoplay'), contains('Autoplay trailer'));
      expect(hits('anime4k'), contains('Anime4K Enhancement'));
      expect(hits('adaptive'), contains('Adaptive colour'));
    });

    test('matches synonyms nobody spells out', () {
      Iterable<String> hits(String q) => settingsLeaves
          .where((l) => l.matches(q, en))
          .map((l) => l.title(en));

      expect(hits('pip'), contains('Auto picture-in-picture'));
      expect(hits('scrobble'), contains('Auto-track'));
      expect(hits('oled'), contains('Pure black background'));
    });

    // The whole point of reading titles through l10n: a French user searching
    // French finds the setting, and the result reads in French.
    test('searches and reads in the active language', () {
      final fr = AppLocalizationsFr();
      final autoplay = settingsLeaves.firstWhere(
        (l) => l.title(en) == 'Autoplay next episode',
      );
      expect(autoplay.title(fr), isNot('Autoplay next episode'));
      expect(autoplay.matches(autoplay.title(fr).toLowerCase(), fr), isTrue);
    });
  });

  group('settingsSearchMatches', () {
    test('tokens match in any order, all of them required', () {
      expect(
        settingsSearchMatches('episode autoplay', 'Autoplay next episode'),
        isTrue,
      );
      expect(
        settingsSearchMatches('autoplay zzz', 'Autoplay next episode'),
        isFalse,
      );
      expect(settingsSearchMatches('auto play', 'Autoplay'), isTrue);
    });

    test('diacritics and fullwidth fold both ways', () {
      expect(settingsSearchMatches('cafe', 'Café mode'), isTrue);
      expect(settingsSearchMatches('café', 'Cafe mode'), isTrue);
      expect(settingsSearchMatches('ＡＵＴＯＰＬＡＹ', 'Autoplay'), isTrue);
      expect(settingsSearchMatches('autoplay', 'Ａｕｔｏｐｌａｙ'), isTrue);
      expect(settingsSearchMatches('1080', '１０８０ｐ quality'), isTrue);
    });

    test('one typo edit in a 4+ token still matches', () {
      // substitute, insert, delete, transpose
      expect(settingsSearchMatches('autoplau', 'Autoplay'), isTrue);
      expect(settingsSearchMatches('autoplayy', 'Autoplay'), isTrue);
      expect(settingsSearchMatches('autoply', 'Autoplay'), isTrue);
      expect(settingsSearchMatches('autpolay', 'Autoplay'), isTrue);
      // two edits do not
      expect(settingsSearchMatches('autoplzz', 'Autoplay'), isFalse);
      expect(settingsSearchMatches('autoplayzz', 'Autoplay'), isFalse);
    });

    test('short tokens never blur, but still match as substrings', () {
      expect(settingsSearchMatches('dub', 'sub'), isFalse);
      expect(settingsSearchMatches('op', 'up next'), isFalse);
      expect(settingsSearchMatches('op', 'opening'), isTrue);
      expect(settingsSearchMatches('pip', 'pip floating window'), isTrue);
      expect(settingsSearchMatches('18', 'sources marked 18+'), isTrue);
    });

    test('empty query matches, symbol-only query matches nothing', () {
      expect(settingsSearchMatches('', 'Autoplay'), isTrue);
      expect(settingsSearchMatches('   ', 'Autoplay'), isTrue);
      expect(settingsSearchMatches('!!!', 'Autoplay'), isFalse);
      expect(settingsSearchMatches('---', 'Autoplay'), isFalse);
      expect(settingsSearchMatches('autoplay', ''), isFalse);
    });
  });
}
