// First-surface l10n gate: boot/Home/login keys must be translated in
// every shipped locale, with no English fallback burned into the
// generated localizations.
//
// The 12 boot keys plus browseTab/forYou/offlineTitle/noAccountConnected
// were missing from 10 locales (and forYou/browseTab held English values
// in id), so non-en/id users saw English on the very first screens,
// including the boot error gate. This gate pins all 16 keys present and
// non-English in all 12 locales. The only values allowed to match the
// template are the proper nouns Firebase and Apple TV.
//
// It also pins the missing-key counts to tool/arb_parity_baseline.json
// exactly: the baseline had drifted 1-2 above the real counts, which
// would have let that many keys silently go missing again. Translating
// more keys (or adding template keys) must re-baseline in the same
// change: tool/check_arb_parity.py --write-baseline.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const firstSurfaceKeys = [
  'bootStageFirebase',
  'bootStageAppleTv',
  'bootStageOfflineProbe',
  'bootStageMediaKit',
  'bootStageHive',
  'bootStageSupabase',
  'bootStageStarting',
  'bootStageFailed',
  'bootContinue',
  'bootRetryWithCount',
  'bootFallbackNote',
  'bootFallbackNoteGeneric',
  'browseTab',
  'forYou',
  'offlineTitle',
  'noAccountConnected',
];

const properNouns = {'bootStageFirebase', 'bootStageAppleTv'};

Set<String> placeholders(String value) =>
    RegExp(r'\{(\w+)\}').allMatches(value).map((m) => m.group(1)!).toSet();

void main() {
  final arbDir = Directory('lib/l10n');
  Map<String, dynamic> loadArb(String locale) => jsonDecode(
        File('${arbDir.path}/app_$locale.arb').readAsStringSync(),
      ) as Map<String, dynamic>;

  final locales = arbDir
      .listSync()
      .whereType<File>()
      .map((f) => f.uri.pathSegments.last)
      .where((name) => name.startsWith('app_') && name.endsWith('.arb'))
      .map((name) => name.substring(4, name.length - 4))
      .toList()
    ..sort();
  final template = loadArb('en');
  final templateKeys =
      template.keys.where((k) => !k.startsWith('@')).toSet();

  test('16 first-surface keys translated in all 12 locales', () {
    expect(locales, hasLength(12), reason: 'shipped locales: $locales');
    expect(firstSurfaceKeys, hasLength(16));
    for (final locale in locales) {
      final arb = loadArb(locale);
      for (final key in firstSurfaceKeys) {
        final value = arb[key];
        expect(value, isA<String>(),
            reason: '$locale is missing $key (English fallback at boot)');
        expect((value as String).trim(), isNotEmpty,
            reason: '$locale $key is empty');
        expect(placeholders(value), placeholders(template[key] as String),
            reason: '$locale $key placeholders differ from template');
        if (locale != 'en' && !properNouns.contains(key)) {
          expect(value, isNot(template[key]),
              reason: '$locale $key still holds the English value');
        }
      }
    }
  });

  test('missing-key counts match the parity baseline exactly', () {
    final baseline = jsonDecode(
      File('tool/arb_parity_baseline.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(baseline.keys.toList()..sort(), locales);
    for (final locale in locales) {
      final keys =
          loadArb(locale).keys.where((k) => !k.startsWith('@')).toSet();
      final missing = templateKeys.difference(keys).length;
      expect(missing, (baseline[locale] as Map)['missing'],
          reason: '$locale missing=$missing but baseline says '
              '${(baseline[locale] as Map)['missing']}; re-baseline with '
              'tool/check_arb_parity.py --write-baseline in the same change');
    }
  });

  test('untranslated.txt lists none of the first-surface keys', () {
    final listed = jsonDecode(
      File('${arbDir.path}/untranslated.txt').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final entry in listed.entries) {
      final keys = (entry.value as List).cast<String>();
      expect(keys.toSet().intersection(firstSurfaceKeys.toSet()), isEmpty,
          reason: 'untranslated.txt[${entry.key}] still lists a '
              'first-surface key; rerun gen-l10n');
    }
  });
}

