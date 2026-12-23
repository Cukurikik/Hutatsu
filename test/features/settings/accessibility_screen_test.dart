import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/accessibility/accessibility_prefs.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/animation_prefs.dart';
import 'package:hutatsu/features/settings/accessibility_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

const _adult = ViewerProfile(id: EntityId('adult-1'), name: 'Parent');
const _kid = ViewerProfile(id: EntityId('kid-1'), name: 'Kid', isKids: true);

class _FakeProfiles extends ViewerProfileStore {
  _FakeProfiles({required this.actor, this.loaded = true});

  final ViewerProfile actor;
  final bool loaded;

  @override
  List<ViewerProfile> get profiles => const [_adult, _kid];

  @override
  ViewerProfile get activeProfile => actor;

  @override
  bool get isLoadedForCurrentUser => loaded;
}

void main() {
  group('accessibility gate', () {
    test('loaded identity passes, unloaded identity locks', () {
      expect(accessibilityBlock(identityLoaded: true), isNull);
      expect(
        accessibilityBlock(identityLoaded: false),
        AccessibilityBlock.identityNotLoaded,
      );
    });

    test('draft normalizes out-of-range scales', () {
      const draft = AccessibilityDraft(
        fontScale: 9,
        highContrast: true,
        reduceMotion: true,
        subtitleScale: 0.1,
      );
      final n = draft.normalized();
      expect(n.fontScale, AccessibilityDraft.maxFontScale);
      expect(n.subtitleScale, AccessibilityDraft.minSubtitleScale);
    });
  });

  group('accessibility centre screen', () {
    late Directory dir;
    late PlaybackPrefs playback;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('a11y_ui_test');
      Hive.init(dir.path);
      await PlaybackPrefs.init();
      await AnimationPrefs.init();
      await AccessibilityPrefs.init();
      playback = PlaybackPrefs();
      IncognitoMode.notifier.value = false;
    });

    tearDown(() async {
      IncognitoMode.notifier.value = false;
      AccessibilityPrefs.resetForTest();
      AnimationPrefs.sessionReduceMotion = null;
      PlaybackPrefs.sessionSubtitleScale = null;
      await Hive.close();
      await dir.delete(recursive: true);
    });

    Widget screen(_FakeProfiles profiles) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AccessibilityScreen(profileStore: profiles, playback: playback),
    );

    void bigSurface(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('kids actor sees the same controls (no age gate)', (
      tester,
    ) async {
      bigSurface(tester);
      await tester.pumpWidget(screen(_FakeProfiles(actor: _kid)));
      await tester.pump();
      expect(find.byType(Slider), findsWidgets);
    });

    testWidgets('unloaded identity sees locked surface', (tester) async {
      await tester.pumpWidget(
        screen(_FakeProfiles(actor: _adult, loaded: false)),
      );
      await tester.pump();
      expect(find.byType(Slider), findsNothing);
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('editing the draft persists nothing until confirmed apply', (
      tester,
    ) async {
      await tester.pumpWidget(screen(_FakeProfiles(actor: _adult)));
      await tester.pump();
      expect(find.byKey(const Key('accessibility-preview')), findsOneWidget);

      // Toggle high contrast in the draft only.
      await tester.ensureVisible(find.text('High contrast'));
      await tester.tap(find.text('High contrast'));
      await tester.pump();
      expect(AccessibilityPrefs.highContrast, isFalse);
      expect(
        Hive.box(AccessibilityPrefs.boxName).get('highContrast'),
        isNull,
      );
      expect(find.textContaining('Unsaved changes'), findsOneWidget);

      // Cancel discards the draft: still nothing persisted.
      await tester.ensureVisible(find.text('Cancel'));
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(find.textContaining('Unsaved changes'), findsNothing);
      expect(AccessibilityPrefs.highContrast, isFalse);

      // Re-toggle, apply, but cancel the confirmation: no write.
      await tester.ensureVisible(find.text('High contrast'));
      await tester.tap(find.text('High contrast'));
      await tester.pump();
      await tester.ensureVisible(find.text('Apply'));
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('Apply these changes?'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(AccessibilityPrefs.highContrast, isFalse);
      expect(
        Hive.box(AccessibilityPrefs.boxName).get('highContrast'),
        isNull,
      );

      // Confirming is covered by the plain applyPersisted test
      // below: Hive writes chained from a fake-zone dialog
      // continuation deadlock in testWidgets, so the widget test
      // stops at proving draft + dialog-cancel write nothing.
      await tester.pump(const Duration(seconds: 5));
      expect(AccessibilityPrefs.highContrast, isFalse);
    });
    testWidgets('incognito apply is session-only and persists nothing', (
      tester,
    ) async {
      bigSurface(tester);
      IncognitoMode.notifier.value = true;
      await tester.pumpWidget(screen(_FakeProfiles(actor: _adult)));
      await tester.pump();
      expect(find.textContaining('session only'), findsWidgets);

      await tester.ensureVisible(find.text('Reduce motion'));
      await tester.tap(find.text('Reduce motion'));
      await tester.pump();
      await tester.ensureVisible(find.text('Apply'));
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Apply'),
        ),
      );
      await tester.pumpAndSettle();

      // Effective immediately for the session...
      expect(AccessibilityPrefs.hasSessionOverride, isTrue);
      expect(AccessibilityPrefs.reduceMotion, isTrue);
      expect(AnimationPrefs.listAnimations, isFalse);
      // ...but nothing was written to any box.
      expect(
        Hive.box(AccessibilityPrefs.boxName).get('highContrast'),
        isNull,
      );
      expect(Hive.box(AnimationPrefs.boxName).get('listAnimations'), isNull);
      expect(Hive.box(PlaybackPrefs.boxName).get('subtitleScale'), isNull);

      // The session override ends with incognito: persisted values
      // (motion on) come back instead of unsaved session values.
      IncognitoMode.notifier.value = false;
      await tester.pump(const Duration(seconds: 5));
      expect(AccessibilityPrefs.hasSessionOverride, isFalse);
      expect(AccessibilityPrefs.reduceMotion, isFalse);
    });


    test("applyPersisted writes every seam; session writes none", () async {
      const draft = AccessibilityDraft(
        fontScale: 1.25,
        highContrast: true,
        reduceMotion: true,
        subtitleScale: 1.3,
      );
      AccessibilityPrefs.applySession(draft);
      expect(AccessibilityPrefs.fontScale, 1.25);
      expect(AccessibilityPrefs.reduceMotion, isTrue);
      expect(playback.subtitleScale, 1.3);
      expect(Hive.box(AccessibilityPrefs.boxName).get("fontScale"), isNull);
      expect(Hive.box(AnimationPrefs.boxName).get("listAnimations"), isNull);
      expect(Hive.box(PlaybackPrefs.boxName).get("subtitleScale"), isNull);

      await AccessibilityPrefs.applyPersisted(draft, playback);
      expect(AccessibilityPrefs.hasSessionOverride, isFalse);
      expect(Hive.box(AccessibilityPrefs.boxName).get("fontScale"), 1.25);
      expect(Hive.box(AccessibilityPrefs.boxName).get("highContrast"), isTrue);
      expect(Hive.box(AnimationPrefs.boxName).get("listAnimations"), isFalse);
      expect(Hive.box(PlaybackPrefs.boxName).get("subtitleScale"), 1.3);
      expect(AnimationPrefs.listAnimations, isFalse);
      expect(playback.subtitleScale, 1.3);
    });

    testWidgets(
      'persisted apply hang hits deadline, error honest, retry applies',
      (tester) async {
        bigSurface(tester);
        var calls = 0;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AccessibilityScreen(
              profileStore: _FakeProfiles(actor: _adult),
              playback: playback,
              applyTimeout: const Duration(milliseconds: 50),
              applyPersisted: (draft, prefs) {
                calls++;
                // First attempt hangs forever (hung prefs layer);
                // the retry succeeds.
                return calls == 1
                    ? Completer<void>().future
                    : Future<void>.value();
              },
            ),
          ),
        );
        await tester.pump();
        await tester.ensureVisible(find.text('High contrast'));
        await tester.tap(find.text('High contrast'));
        await tester.pump();
        await tester.ensureVisible(find.text('Apply'));
        await tester.tap(find.text('Apply'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Apply'),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        // Deadline passes: honest error, draft still dirty, Apply
        // alive again instead of busy forever.
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        expect(find.text('Something went wrong'), findsOneWidget);
        expect(find.textContaining('Unsaved changes'), findsOneWidget);
        final apply = tester.widget<FilledButton>(
          find.ancestor(
            of: find.text('Apply'),
            matching: find.byType(FilledButton),
          ),
        );
        expect(apply.onPressed, isNotNull);
        // Retry reaches the write again and succeeds.
        await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Apply'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 5));
        expect(calls, 2);
        expect(find.textContaining('Unsaved changes'), findsNothing);
      },
    );

    testWidgets('subtitle slider draft does not touch PlaybackPrefs', (
      tester,
    ) async {
      bigSurface(tester);
      await tester.pumpWidget(screen(_FakeProfiles(actor: _adult)));
      await tester.pump();
      final sliders = find.byType(Slider);
      expect(sliders, findsNWidgets(2));
      await tester.ensureVisible(sliders.last);
      await tester.drag(sliders.last, const Offset(200, 0));
      await tester.pump();
      expect(find.textContaining('Unsaved changes'), findsOneWidget);
      expect(playback.subtitleScale, 1.0);
      expect(Hive.box(PlaybackPrefs.boxName).get('subtitleScale'), isNull);
    });
  });
}
