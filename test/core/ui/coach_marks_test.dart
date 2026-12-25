import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/coach_mark_banner.dart';
import 'package:hutatsu/core/ui/coach_marks.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('coach_marks_test');
    Hive.init(dir.path);
    CoachMarks.debugResetForTest();
    await CoachMarks.init();
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  group('CoachMarks store', () {
    test('shows once per feature per profile', () async {
      const def = CoachMarkRegistry.settingsSearch;
      expect(
        CoachMarks.shouldShow(def, profileId: 'p1'),
        isTrue,
      );
      await CoachMarks.dismiss(def, profileId: 'p1', incognito: false);
      expect(
        CoachMarks.shouldShow(def, profileId: 'p1'),
        isFalse,
      );
      // Another profile still gets its own first sighting.
      expect(
        CoachMarks.shouldShow(def, profileId: 'p2'),
        isTrue,
      );
      // And another feature on the same profile is unaffected.
      expect(
        CoachMarks.shouldShow(
          CoachMarkRegistry.downloadsLibrary,
          profileId: 'p1',
        ),
        isTrue,
      );
    });

    test('seen state survives re-init from the box', () async {
      await CoachMarks.dismiss(
        CoachMarkRegistry.downloadsLibrary,
        profileId: 'p1',
        incognito: false,
      );
      CoachMarks.debugResetForTest();
      await CoachMarks.init();
      expect(
        CoachMarks.shouldShow(
          CoachMarkRegistry.downloadsLibrary,
          profileId: 'p1',
        ),
        isFalse,
      );
    });

    test('global switch hides every mark and persists', () async {
      await CoachMarks.setEnabled(false);
      for (final def in CoachMarkRegistry.all) {
        expect(
          CoachMarks.shouldShow(def, profileId: 'p1'),
          isFalse,
        );
      }
      CoachMarks.debugResetForTest();
      await CoachMarks.init();
      expect(CoachMarks.enabled, isFalse);
    });

    test('incognito dismissal is session-only, never persisted', () async {
      const def = CoachMarkRegistry.settingsSearch;
      await CoachMarks.dismiss(def, profileId: 'p1', incognito: true);
      expect(
        CoachMarks.shouldShow(def, profileId: 'p1'),
        isFalse,
      );
      CoachMarks.debugResetForTest();
      await CoachMarks.init();
      expect(
        CoachMarks.shouldShow(def, profileId: 'p1'),
        isTrue,
      );
    });

    test('fail-closed: unknown id and empty profile hide', () {
      const unknown = CoachMarkDef('nope', kidsSafe: true);
      expect(CoachMarks.shouldShow(unknown, profileId: 'p1'), isFalse);
      expect(
        CoachMarks.shouldShow(CoachMarkRegistry.settingsSearch, profileId: ''),
        isFalse,
      );
      // No age gate: a registered mark shows regardless of kidsSafe.
      const notKidsSafe = CoachMarkDef('settingsSearch', kidsSafe: false);
      expect(CoachMarks.shouldShow(notKidsSafe, profileId: 'p1'), isTrue);
    });

    test('registry ids are unique and stable', () {
      final ids = CoachMarkRegistry.all.map((d) => d.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids, containsAll(<String>['settingsSearch', 'downloadsLibrary']));
    });
  });

  group('CoachMarkBanner', () {
    testWidgets('hidden when identity is not registered (fail-closed)',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CoachMarkBanner(
              def: CoachMarkRegistry.settingsSearch,
              title: 'Title',
              body: 'Body',
            ),
          ),
        ),
      );
      expect(find.text('Title'), findsNothing);
    });
  });
}
