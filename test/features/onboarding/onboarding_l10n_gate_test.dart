// Onboarding l10n gate (P0 RB1 isi ulang): the TV onboarding used to
// tell first users the app "comes with no sources built in — you add
// your own", contradicting the built-in sources a fresh install must
// show. Pin the corrected copy in every locale, and pin the formerly
// hard-coded onboarding strings present in en + id.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final arbDir = Directory('lib/l10n');
  Map<String, dynamic> loadArb(String locale) => jsonDecode(
        File('${arbDir.path}/app_$locale.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
  final locales = arbDir
      .listSync()
      .whereType<File>()
      .map((f) => f.uri.pathSegments.last)
      .where((n) => n.startsWith('app_') && n.endsWith('.arb'))
      .map((n) => n.substring(4, n.length - 4))
      .toList()
    ..sort();

  const stale = [
    'no sources built in',
    'tanpa sumber bawaan',
    'onboardingPickEcosystem',
    'onboardingAddRepository',
    'onboardingBrowseAndInstall',
  ];
  const newKeys = [
    'onboardingReplay',
    'onboardingYouAreSignedIn',
    'onboardingContinueWithoutAccount',
    'onboardingContinueWithoutAccountBody',
    'onboardingMakeItYours',
    'onboardingPersonalIntro',
    'onboardingPickGenresHint',
    'onboardingBringYourList',
    'onboardingBringYourListBody',
    'onboardingImportMyList',
    'onboardingSkipForNow',
    'onboardingBlockIncognito',
    'onboardingBlockIdentityLoading',
    'onboardingBlockNeedsAccount',
    'onboardingImportEmpty',
    'onboardingImportAdded',
    'onboardingImportAlreadyThere',
    'onboardingImportPrivateSkipped',
    'onboardingImportLeftForLater',
    'onboardingImportFailed',
    'onboardingImportStoppedEarly',
    'onboardingBuiltInReady',
    'onboardingAddMoreAnytime',
    'onboardingManageProviders',
  ];

  test('no locale still claims there are no built-in sources', () {
    for (final locale in locales) {
      final raw = File('${arbDir.path}/app_$locale.arb').readAsStringSync();
      for (final s in stale) {
        expect(raw.contains(s), isFalse, reason: '$locale contains "$s"');
      }
      final arb = loadArb(locale);
      expect(arb['onboardingTvSubtitle'], isA<String>(), reason: locale);
      expect(arb['onboardingBuiltInReady'], isA<String>(), reason: locale);
    }
  });

  test('onboarding keys present in en and id, id actually translated', () {
    final en = loadArb('en');
    final id = loadArb('id');
    for (final k in newKeys) {
      expect(en[k], isA<String>(), reason: 'en missing $k');
      expect(id[k], isA<String>(), reason: 'id missing $k');
      expect(id[k], isNot(en[k]), reason: 'id $k is English fallback');
    }
  });

  test('onboarding screens carry no hard-coded English literals', () {
    const literals = [
      "'Replay onboarding'",
      "'You are signed in'",
      "'Continue without account'",
      "'Make it yours'",
      "'Bring your list'",
      "'Import my list'",
      "'Skip for now'",
    ];
    for (final f in [
      'lib/features/onboarding/how_it_works.dart',
      'lib/features/onboarding/onboarding_pages.dart',
      'lib/features/onboarding/personal_setup_page.dart',
    ]) {
      final src = File(f).readAsStringSync();
      for (final lit in literals) {
        expect(src.contains(lit), isFalse, reason: '$f contains $lit');
      }
    }
  });
}
