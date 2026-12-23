import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';

/// Siklus39: EchoInstallException must carry a kind, not a raw
/// English string, so the sources screen can localize it in
/// every locale (the last error.message surface in sources).
void main() {
  test('kind carries the exact English baseline message', () {
    expect(
      const EchoInstallException(EchoInstallErrorKind.repositoryRemoved)
          .message,
      'This repository was removed.',
    );
    expect(
      const EchoInstallException(EchoInstallErrorKind.noLongerActive)
          .toString(),
      'This extension is no longer active.',
    );
    expect(
      const EchoInstallException(
        EchoInstallErrorKind.hostHttp,
        status: 503,
      ).message,
      'The host answered HTTP 503.',
    );
    expect(
      const EchoInstallException(
        EchoInstallErrorKind.noSupportedExtensionsFiltered,
        count: 7,
      ).message,
      contains('7 filtered out'),
    );
  });

  test('every kind has an ARB entry in all 12 locales', () {
    const locales = [
      'en', 'id', 'ja', 'ar', 'de', 'es', 'fr', 'it', 'pt', 'tr', 'zh',
      'zh_TW',
    ];
    final arbs = <String, Map<String, dynamic>>{
      for (final locale in locales)
        locale: jsonDecode(
          File('lib/l10n/app_$locale.arb').readAsStringSync(),
        ) as Map<String, dynamic>,
    };
    for (final kind in EchoInstallErrorKind.values) {
      final key =
          'echoInstall${kind.name[0].toUpperCase()}${kind.name.substring(1)}';
      for (final locale in locales) {
        final value = arbs[locale]![key];
        expect(value, isA<String>(), reason: '$key missing in $locale');
        expect((value as String).trim(), isNotEmpty,
            reason: '$key empty in $locale');
      }
      // A real translation, not the English string copied over.
      expect(arbs['id']![key], isNot(arbs['en']![key]),
          reason: '$key untranslated in id');
      expect(arbs['ja']![key], isNot(arbs['en']![key]),
          reason: '$key untranslated in ja');
    }
  });

  test('sources screen localizes by kind, never error.message', () {
    final screen =
        File('lib/features/sources/echo_sources_screen.dart')
            .readAsStringSync();
    expect(screen, isNot(contains('return error.message')));
    expect(screen, contains('error.kind'));
    final manager =
        File('lib/core/echo/echo_manager.dart').readAsStringSync();
    expect(manager, isNot(contains('EchoInstallException(e.message)')));
  });

  test('siklus41 SourcesLocked snack localized in all 12 locales', () {
    // Review silang 39: the Echo sources screen printed
    // SourcesLockedException.toString() - raw English in every
    // locale. The locked-profile wording already exists in all
    // 12 ARBs (the hutatsu sources screen uses it for the same
    // exception); Echo must use that key, never the exception.
    final screen =
        File('lib/features/sources/echo_sources_screen.dart')
            .readAsStringSync();
    expect(screen, isNot(contains('error.toString()')));
    expect(screen, contains('profileUsePrimarySourcesOnSubtitle'));
    const locales = [
      'en', 'id', 'ja', 'ar', 'de', 'es', 'fr', 'it', 'pt', 'tr', 'zh',
      'zh_TW',
    ];
    final arbs = <String, Map<String, dynamic>>{
      for (final locale in locales)
        locale: jsonDecode(
          File('lib/l10n/app_$locale.arb').readAsStringSync(),
        ) as Map<String, dynamic>,
    };
    for (final locale in locales) {
      final value = arbs[locale]!['profileUsePrimarySourcesOnSubtitle'];
      expect(value, isA<String>(), reason: 'missing in $locale');
      expect((value as String).trim(), isNotEmpty,
          reason: 'empty in $locale');
    }
    expect(
      arbs['id']!['profileUsePrimarySourcesOnSubtitle'],
      isNot(arbs['en']!['profileUsePrimarySourcesOnSubtitle']),
      reason: 'untranslated in id',
    );
    expect(
      arbs['ja']!['profileUsePrimarySourcesOnSubtitle'],
      isNot(arbs['en']!['profileUsePrimarySourcesOnSubtitle']),
      reason: 'untranslated in ja',
    );
    // Siklus42 (review silang 41 jarum): every non-English
    // locale, not just id/ja, must differ from the English
    // string - a copied-over locale is untranslated.
    for (final locale in locales.where((l) => l != 'en')) {
      expect(
        arbs[locale]!['profileUsePrimarySourcesOnSubtitle'],
        isNot(arbs['en']!['profileUsePrimarySourcesOnSubtitle']),
        reason: 'untranslated in $locale',
      );
    }
  });

  test('siklus44 SourcesLocked snack localized on other source screens',
      () {
    // Review silang 43 jarum 4: hayase/kotatsu/lnreader/
    // nuvio/seanime/shosetsu still printed the raw English
    // SourcesLockedException; every source screen must
    // use the same localized key as Echo (12 locales,
    // proven above), never the exception text.
    for (final screen in const [
      'hayase_sources_screen.dart',
      'kotatsu_sources_screen.dart',
      'lnreader_sources_screen.dart',
      'nuvio_sources_screen.dart',
      'seanime_sources_screen.dart',
      'shosetsu_sources_screen.dart',
    ]) {
      final source =
          File('lib/features/sources/$screen').readAsStringSync();
      expect(source, contains('profileUsePrimarySourcesOnSubtitle'),
          reason: '$screen must localize the locked snack');
      expect(source, isNot(contains('SourcesLockedException.message')),
          reason: '$screen prints raw English message');
      expect(
        source,
        isNot(contains('return error.toString()')),
        reason: '$screen returns raw English toString',
      );
    }
  });

  test('siklus45 locked wording fits sources, non-locked not swallowed',
      () {
    // Review silang 44 jarum 3: the shared key must read
    // as sources wording (not profile/subtitle leftover)
    // and a non-SourcesLocked error on the six screens
    // must not turn into the locked message.
    final en = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync())
        as Map<String, dynamic>;
    final id = jsonDecode(File('lib/l10n/app_id.arb').readAsStringSync())
        as Map<String, dynamic>;
    expect(en['profileUsePrimarySourcesOnSubtitle'],
        contains('sources'));
    expect(en['profileUsePrimarySourcesOnSubtitle'],
        contains('add or remove'));
    expect(id['profileUsePrimarySourcesOnSubtitle'],
        contains('sumber'));
    for (final screen in const [
      'hayase_sources_screen.dart',
      'nuvio_sources_screen.dart',
      'seanime_sources_screen.dart',
      'shosetsu_sources_screen.dart',
    ]) {
      final source =
          File('lib/features/sources/$screen').readAsStringSync();
      // Install errors keep their own message and other
      // errors keep the generic request-failed wording;
      // only SourcesLockedException gets the locked key.
      // Rotasi RB5 vc23900: main mengganti pesan mentah
      // error.message dengan kind enum terlokalisasi; pin
      // mengikuti bentuk yang lebih kuat itu.
      expect(source, contains('InstallException) {'),
          reason: '$screen install error branch');
      expect(source, contains('InstallErrorKind'),
          reason: '$screen install kind branch');
      expect(source, isNot(contains('return error.message')),
          reason: '$screen must not print raw install message');
      expect(source, contains('RequestFailed'),
          reason: '$screen generic error branch');
      expect(
          source.indexOf('SourcesLockedException'),
          greaterThan(source.indexOf('InstallException')),
          reason: '$screen locked branch after install branch');
    }
    final kotatsu =
        File('lib/features/sources/kotatsu_sources_screen.dart')
            .readAsStringSync();
    expect(kotatsu, contains('on SourcesLockedException'));
    expect(kotatsu, isNot(contains('catch (e)')),
        reason: 'kotatsu must not swallow other errors as locked');
    final lnreader =
        File('lib/features/sources/lnreader_sources_screen.dart')
            .readAsStringSync();
    expect(lnreader, contains('owners.isLocked'),
        reason: 'lnreader locked wording only behind isLocked');
  });
}
