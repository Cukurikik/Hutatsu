import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/spoiler_shield.dart';
import 'package:hutatsu/features/settings/spoiler_shield_toggle_row.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  group('spoiler shield gate logic', () {
    test('covers only unwatched, not-in-progress, enabled items', () {
      expect(
        spoilerShieldShouldCover(enabled: true, watched: false, inProgress: false),
        isTrue,
      );
      expect(
        spoilerShieldShouldCover(enabled: false, watched: false, inProgress: false),
        isFalse,
      );
      expect(
        spoilerShieldShouldCover(enabled: true, watched: true, inProgress: false),
        isFalse,
      );
      expect(
        spoilerShieldShouldCover(enabled: true, watched: false, inProgress: true),
        isFalse,
      );
    });

    test('toggle needs a loaded identity', () {
      expect(spoilerShieldCanToggle(identityLoaded: true), isTrue);
      expect(spoilerShieldCanToggle(identityLoaded: false), isFalse);
    });

    test('reveal: unloaded blocked, Kids+adult blocked, rest allowed', () {
      expect(
        spoilerShieldCanReveal(
          identityLoaded: false,
          isKidsProfile: false,
          isAdultTitle: false,
        ),
        isFalse,
      );
      expect(
        spoilerShieldCanReveal(
          identityLoaded: true,
          isKidsProfile: true,
          isAdultTitle: true,
        ),
        isFalse,
      );
      expect(
        spoilerShieldCanReveal(
          identityLoaded: true,
          isKidsProfile: true,
          isAdultTitle: false,
        ),
        isTrue,
      );
      expect(
        spoilerShieldCanReveal(
          identityLoaded: true,
          isKidsProfile: false,
          isAdultTitle: true,
        ),
        isTrue,
      );
    });
  });

  group('SpoilerShieldPrefs', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('spoiler_shield_test');
      Hive.init(dir.path);
      SpoilerShieldPrefs.debugResetSession();
      IncognitoMode.notifier.value = false;
    });

    tearDown(() async {
      await Hive.close();
      IncognitoMode.notifier.value = false;
      SpoilerShieldPrefs.debugResetSession();
      if (dir.existsSync()) await dir.delete(recursive: true);
    });

    test('defaults off, per profile, wrong type reads off', () async {
      const a = ProfileId('profile-a');
      const b = ProfileId('profile-b');
      expect(SpoilerShieldPrefs.enabledFor(a, incognito: false), isFalse);
      await SpoilerShieldPrefs.setEnabled(a, true, incognito: false);
      expect(SpoilerShieldPrefs.enabledFor(a, incognito: false), isTrue);
      // Another profile never inherits the preference.
      expect(SpoilerShieldPrefs.enabledFor(b, incognito: false), isFalse);
      await Hive.box(SpoilerShieldPrefs.boxName)
          .put(SpoilerShieldPrefs.keyFor(a), 'yes');
      expect(SpoilerShieldPrefs.enabledFor(a, incognito: false), isFalse);
    });

    test('incognito toggle is session-only and dropped on exit', () async {
      const a = ProfileId('profile-a');
      IncognitoMode.notifier.value = true;
      await SpoilerShieldPrefs.setEnabled(a, true, incognito: true);
      expect(SpoilerShieldPrefs.enabledFor(a, incognito: true), isTrue);
      // Nothing persisted for the profile.
      expect(SpoilerShieldPrefs.enabledFor(a, incognito: false), isFalse);
      // Leaving incognito drops the session value.
      IncognitoMode.notifier.value = false;
      IncognitoMode.notifier.value = true;
      expect(SpoilerShieldPrefs.enabledFor(a, incognito: true), isFalse);
    });

    test('default profile uses the legacy unscoped key', () {
      expect(SpoilerShieldPrefs.keyFor(kDefaultProfileId), 'spoilerShield');
      expect(
        SpoilerShieldPrefs.keyFor(const ProfileId('profile-a')),
        startsWith('p:profile-a::'),
      );
    });
  });

  group('SpoilerShield widget', () {
    setUp(SpoilerShieldReveals.debugClear);

    Widget shield({
      bool covered = true,
      bool canReveal = true,
      String itemKey = 'scope|show|ep1',
      VoidCallback? onRowTap,
    }) => _host(
      InkWell(
        onTap: onRowTap,
        child: SpoilerShield(
          covered: covered,
          canReveal: canReveal,
          itemKey: itemKey,
          revealLabel: 'Tap to reveal spoiler',
          child: const Text('secret synopsis'),
        ),
      ),
    );

    testWidgets('covered: blurred, semantics hidden, tap reveals only it',
        (tester) async {
      var rowTaps = 0;
      await tester.pumpWidget(shield(onRowTap: () => rowTaps++));
      expect(find.byType(ImageFiltered), findsOneWidget);
      expect(find.text('Tap to reveal spoiler'), findsOneWidget);
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel(RegExp('Tap to reveal spoiler')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('secret synopsis')), findsNothing);
      handle.dispose();

      await tester.tap(find.byType(SpoilerShield));
      await tester.pump();
      expect(find.byType(ImageFiltered), findsNothing);
      expect(find.text('secret synopsis'), findsOneWidget);
      // Revealing never plays the episode underneath.
      expect(rowTaps, 0);
    });

    testWidgets('reveal is per item and shared across surfaces',
        (tester) async {
      await tester.pumpWidget(
        _host(
          Column(
            children: [
              SpoilerShield(
                covered: true,
                canReveal: true,
                itemKey: 'scope|show|ep1',
                revealLabel: 'reveal one',
                compact: true,
                child: const Text('thumb one'),
              ),
              SpoilerShield(
                covered: true,
                canReveal: true,
                itemKey: 'scope|show|ep1',
                revealLabel: 'reveal one',
                child: const Text('synopsis one'),
              ),
              SpoilerShield(
                covered: true,
                canReveal: true,
                itemKey: 'scope|show|ep2',
                revealLabel: 'reveal two',
                child: const Text('synopsis two'),
              ),
            ],
          ),
        ),
      );
      expect(find.byType(ImageFiltered), findsNWidgets(3));
      await tester.tap(find.text('reveal one').first);
      await tester.pump();
      // Thumbnail + synopsis of ep1 open; ep2 stays covered.
      expect(find.byType(ImageFiltered), findsOneWidget);
      expect(find.text('reveal two'), findsOneWidget);
    });

    testWidgets('canReveal false: cover is inert', (tester) async {
      await tester.pumpWidget(shield(canReveal: false));
      await tester.tap(find.byType(SpoilerShield));
      await tester.pump();
      expect(find.byType(ImageFiltered), findsOneWidget);
    });

    testWidgets('not covered: child renders untouched', (tester) async {
      await tester.pumpWidget(shield(covered: false));
      expect(find.byType(ImageFiltered), findsNothing);
      expect(find.text('secret synopsis'), findsOneWidget);
    });
  });

  group('SpoilerShieldToggleRow', () {
    testWidgets('off + identity loaded: tap enables', (tester) async {
      bool? changed;
      await tester.pumpWidget(
        _host(
          SpoilerShieldToggleRow(
            value: false,
            canToggle: true,
            onChanged: (v) => changed = v,
          ),
        ),
      );
      expect(find.text('Spoiler shield'), findsOneWidget);
      await tester.tap(find.text('Spoiler shield'));
      expect(changed, isTrue);
    });

    testWidgets('off + identity unloaded: disabled with reason',
        (tester) async {
      bool? changed;
      await tester.pumpWidget(
        _host(
          SpoilerShieldToggleRow(
            value: false,
            canToggle: false,
            onChanged: (v) => changed = v,
          ),
        ),
      );
      expect(
        find.text('Unavailable before your profile loads.'),
        findsOneWidget,
      );
      final sw = tester.widget<Switch>(find.byType(Switch));
      expect(sw.onChanged, isNull);
      await tester.tap(find.text('Spoiler shield'), warnIfMissed: false);
      expect(changed, isNull);
    });

    testWidgets('on + identity unloaded: still turn-off-able',
        (tester) async {
      bool? changed;
      await tester.pumpWidget(
        _host(
          SpoilerShieldToggleRow(
            value: true,
            canToggle: false,
            onChanged: (v) => changed = v,
          ),
        ),
      );
      await tester.tap(find.text('Spoiler shield'));
      expect(changed, isFalse);
    });
  });
}
