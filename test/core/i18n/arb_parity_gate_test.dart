// B15 audit-skills gate: ARB parity/plural/RTL + Material 3 invariants.
//
// The Python checker (tool/check_arb_parity.py) is the full report; this
// gate keeps the same invariants inside the test suite so a merge cannot
// silently regress them. Missing/extra/duplicate keys are ratcheted
// against tool/arb_parity_baseline.json (single source of truth, shared
// with the checker): the counts may only shrink. Placeholder parity,
// plural structure, empty values, @@locale, orphan metadata and a stale
// untranslated.txt are hard failures with no ratchet.
//
// Material 3 / predictive back / edge-to-edge pins: predictive back stays
// OFF on purpose (route-snapshot freeze on a confirmed MediaTek/Mali
// device under Impeller, see AndroidManifest.xml) until both the theme
// transition builder exists AND that device is re-tested. This gate fails
// if someone flips it without that work. Edge-to-edge cutout handling
// (shortEdges on LaunchTheme) and supportsRtl are pinned the same way.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/theme/app_theme.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// ICU argument names + plural category sets, mirroring
/// tool/check_arb_parity.py: branch text such as `one{tracker}` is not a
/// placeholder, a nested `{count}` inside a branch is.
({Set<String> args, List<Set<String>> plurals}) icu(String message) {
  final args = <String>{};
  final plurals = <Set<String>>[];
  var i = 0;
  final n = message.length;
  bool isNameChar(String c) =>
      RegExp(r'[A-Za-z0-9_]').hasMatch(c);
  while (i < n) {
    if (message[i] != '{') {
      i++;
      continue;
    }
    var j = i + 1;
    while (j < n && (message[j] == ' ' || message[j] == '\t')) {
      j++;
    }
    final start = j;
    while (j < n && isNameChar(message[j])) {
      j++;
    }
    final name = message.substring(start, j);
    var k = j;
    while (k < n && (message[k] == ' ' || message[k] == '\t')) {
      k++;
    }
    if (name.isEmpty || k >= n || (message[k] != ',' && message[k] != '}')) {
      i++; // literal brace in prose
      continue;
    }
    args.add(name);
    if (message[k] == '}') {
      i = k + 1;
      continue;
    }
    k++;
    while (k < n && (message[k] == ' ' || message[k] == '\t')) {
      k++;
    }
    final tStart = k;
    while (k < n && isNameChar(message[k])) {
      k++;
    }
    final kind = message.substring(tStart, k);
    while (k < n && (message[k] == ' ' || message[k] == '\t')) {
      k++;
    }
    if (k < n && message[k] == ',') k++;
    if (kind == 'plural' || kind == 'select' || kind == 'selectordinal') {
      final categories = <String>{};
      while (k < n) {
        while (k < n && (message[k] == ' ' || message[k] == '\t')) {
      k++;
    }
        if (k < n && message[k] == '}') {
          k++;
          break;
        }
        final sStart = k;
        while (k < n && message[k] != '{' && message[k] != ' ' && message[k] != '\t') {
          k++;
        }
        final selector = message.substring(sStart, k);
        while (k < n && (message[k] == ' ' || message[k] == '\t')) {
      k++;
    }
        if (k < n && message[k] == '{') {
          var depth = 1;
          final bStart = k + 1;
          k++;
          while (k < n && depth > 0) {
            if (message[k] == '{') depth++;
            if (message[k] == '}') depth--;
            k++;
          }
          final sub = icu(message.substring(bStart, k - 1));
          args.addAll(sub.args);
          plurals.addAll(sub.plurals);
          if (selector.isNotEmpty) categories.add(selector);
        } else {
          break;
        }
      }
      if (kind != 'select') plurals.add(categories);
      i = k;
    } else {
      var depth = 1;
      k++;
      while (k < n && depth > 0) {
        if (message[k] == '{') depth++;
        if (message[k] == '}') depth--;
        k++;
      }
      i = k;
    }
  }
  return (args: args, plurals: plurals);
}

/// Duplicate top-level keys: jsonDecode keeps the last value silently, so
/// scan the raw text for `"key":` at line starts (ARB files are written
/// one key per line by gen-l10n; nested metadata keys are indented deeper
/// and quoted differently, and a duplicate found here is re-verified by
/// the Python checker which parses pairs exactly).
List<String> duplicateKeys(String raw) {
  final seen = <String>{};
  final dups = <String>[];
  for (final line in raw.split('\n')) {
    final m = RegExp(r'^\t"([^"]+)":').firstMatch(line) ??
        RegExp(r'^  "([^"]+)":').firstMatch(line);
    if (m == null) continue;
    final key = m.group(1)!;
    if (!seen.add(key) && !dups.contains(key)) dups.add(key);
  }
  return dups;
}

void main() {
  final arbDir = Directory('lib/l10n');
  final baseline = jsonDecode(
    File('tool/arb_parity_baseline.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  Map<String, dynamic> loadArb(String locale) => jsonDecode(
        File('${arbDir.path}/app_$locale.arb').readAsStringSync(),
      ) as Map<String, dynamic>;

  final template = loadArb('en');
  final templateKeys =
      template.keys.where((k) => !k.startsWith('@')).toSet();
  final locales = arbDir
      .listSync()
      .whereType<File>()
      .map((f) => f.uri.pathSegments.last)
      .where((name) => name.startsWith('app_') && name.endsWith('.arb'))
      .map((name) => name.substring(4, name.length - 4))
      .toList()
    ..sort();

  group('ARB parity ratchet (baseline may only shrink)', () {
    test('every shipped locale is in the baseline and vice versa', () {
      expect(locales, baseline.keys.toList()..sort());
    });

    for (final locale in locales) {
      test('$locale missing/extra/duplicate within baseline', () {
        final mapping = loadArb(locale);
        final keys = mapping.keys.where((k) => !k.startsWith('@')).toSet();
        final base = baseline[locale] as Map<String, dynamic>;
        final missing = templateKeys.difference(keys);
        expect(
          missing.length,
          lessThanOrEqualTo(base['missing'] as int),
          reason: '$locale missing keys grew past baseline '
              '${base['missing']} -> ${missing.length}; translate or '
              'consciously re-baseline with tool/check_arb_parity.py',
        );
        final extra = keys.difference(templateKeys);
        expect(extra, everyElement(isIn(base['extra'] as List)),
            reason: '$locale has extra keys not in template: $extra');
        final raw =
            File('${arbDir.path}/app_$locale.arb').readAsStringSync();
        expect(duplicateKeys(raw),
            everyElement(isIn(base['duplicates'] as List)),
            reason: '$locale has new duplicate keys');
      });
    }
  });

  group('ARB hard checks (no ratchet)', () {
    test('@@locale, empty values, orphan metadata', () {
      for (final locale in locales) {
        final mapping = loadArb(locale);
        expect(mapping['@@locale'], locale, reason: 'app_$locale.arb');
        for (final entry in mapping.entries) {
          if (entry.key.startsWith('@@')) continue;
          if (entry.key.startsWith('@')) {
            expect(mapping.containsKey(entry.key.substring(1)), isTrue,
                reason: '$locale orphan metadata ${entry.key}');
            continue;
          }
          expect(entry.value, isA<String>(),
              reason: '$locale ${entry.key} not a string');
          expect((entry.value as String).trim(), isNotEmpty,
              reason: '$locale ${entry.key} is empty');
        }
      }
    });

    test('placeholder parity and plural structure vs template', () {
      const validCategories = {'zero', 'one', 'two', 'few', 'many', 'other'};
      for (final locale in locales) {
        final mapping = loadArb(locale);
        for (final key in templateKeys) {
          final value = mapping[key];
          if (value is! String) continue; // missing: ratchet above
          final want = icu(template[key] as String);
          final got = icu(value);
          expect(got.args, want.args,
              reason: '$locale $key placeholders ${got.args} != ${want.args}');
          if (want.plurals.isNotEmpty) {
            expect(got.plurals, isNotEmpty,
                reason: '$locale $key lost the template plural');
          }
          for (final categories in got.plurals) {
            for (final c in categories) {
              expect(
                validCategories.contains(c) ||
                    RegExp(r'^=\d+$').hasMatch(c),
                isTrue,
                reason: '$locale $key invalid plural category $c',
              );
            }
            expect(categories, contains('other'),
                reason: '$locale $key plural has no other branch');
            if (locale == 'ar' && want.plurals.isNotEmpty) {
              final satisfied = {...categories};
              if (categories.contains('=0')) satisfied.add('zero');
              if (categories.contains('=1')) satisfied.add('one');
              if (categories.contains('=2')) satisfied.add('two');
              expect(satisfied, containsAll(validCategories),
                  reason: 'ar $key must carry all six CLDR categories');
            }
          }
        }
      }
    });

    test('untranslated.txt mirrors the real missing sets', () {
      final listed = jsonDecode(
        File('${arbDir.path}/untranslated.txt').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final locale in locales.where((l) => l != 'en')) {
        final keys =
            loadArb(locale).keys.where((k) => !k.startsWith('@')).toSet();
        final missing = templateKeys.difference(keys).toList()..sort();
        final listedKeys = (listed[locale] as List).cast<String>()..sort();
        expect(listedKeys, missing,
            reason: 'untranslated.txt[$locale] stale; rerun gen-l10n');
      }
    });

    test('ICU scanner: branch words are not placeholders', () {
      expect(
        icu('My List + {count} {count, plural, one{tracker} '
                'other{trackers}}')
            .args,
        {'count'},
      );
      expect(
        icu('{count, plural, one{1 Chapter} other{{count} Chapters}}')
            .plurals
            .single,
        {'one', 'other'},
      );
      expect(icu('Remove {title}?').args, {'title'});
    });
  });

  group('RTL', () {
    test('Arabic ships in supportedLocales and locale options', () {
      expect(AppLocalizations.supportedLocales,
          contains(const Locale('ar')));
    });

    testWidgets('Arabic locale resolves to RTL directionality',
        (tester) async {
      late TextDirection direction;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              direction = Directionality.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pump();
      expect(direction, TextDirection.rtl);
    });

    testWidgets('English locale stays LTR', (tester) async {
      late TextDirection direction;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              direction = Directionality.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pump();
      expect(direction, TextDirection.ltr);
    });
  });

  group('Material 3 / predictive back / edge-to-edge pins', () {
    test('app theme is Material 3', () {
      final theme = buildAppTheme();
      expect(theme.useMaterial3, isTrue);
      expect(theme.splashFactory, InkSparkle.splashFactory);
    });

    test('predictive back stays off until builder + device re-test', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(
        manifest,
        contains('android:enableOnBackInvokedCallback="false"'),
        reason: 'Flipping predictive back on reintroduces the confirmed '
            'MediaTek/Mali route-snapshot freeze. It needs a '
            'PredictiveBackPageTransitionsBuilder in the theme AND a '
            're-test on that device first (see manifest comment).',
      );
      final themeSource =
          File('lib/core/theme/app_theme.dart').readAsStringSync();
      expect(themeSource, isNot(contains('PredictiveBack')),
          reason: 'theme gained a predictive-back builder; update the '
              'manifest pin and this gate together, with device proof');
    });

    test('supportsRtl and display-cutout edge-to-edge stay declared', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android:supportsRtl="true"'));
      final styles = File('android/app/src/main/res/values/styles.xml')
          .readAsStringSync();
      expect(styles, contains('windowLayoutInDisplayCutoutMode'));
      expect(styles, contains('shortEdges'),
          reason: 'cutout edge-to-edge regresses to a black band in '
              'landscape player without shortEdges on LaunchTheme');
    });
  });
}
