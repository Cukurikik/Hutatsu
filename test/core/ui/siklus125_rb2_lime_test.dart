import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/coach_marks.dart';

// Siklus125 lime: CoachMarks used a plain Hive.box('ui_prefs')
// call in _open (init/dismiss/setEnabled) — a foreign-typed
// shared box crashed HiveError, and init cast the enabled flag
// `as bool` so junk values crashed too. Fail closed: defaults,
// writes inert zero-write, foreign box untouched, never reopened.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('coach125');
    Hive.init(dir.path);
    CoachMarks.debugResetForTest();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign-typed box: init defaults, writes inert zero-write',
      () async {
    final foreign = await Hive.openBox<int>(CoachMarks.boxName);
    await foreign.put('keep', 7);
    await CoachMarks.init();
    expect(CoachMarks.enabled, isTrue);
    expect(
      CoachMarks.shouldShow(
        CoachMarkRegistry.settingsSearch,
        profileId: 'p1',
        isKids: false,
      ),
      isTrue,
    );
    await CoachMarks.dismiss(
      CoachMarkRegistry.settingsSearch,
      profileId: 'p1',
      incognito: false,
    );
    expect(
      CoachMarks.shouldShow(
        CoachMarkRegistry.settingsSearch,
        profileId: 'p1',
        isKids: false,
      ),
      isFalse,
    );
    await CoachMarks.setEnabled(false);
    expect(CoachMarks.enabled, isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('junk enabled/seen values default, valid state round-trips',
      () async {
    final box = await Hive.openBox(CoachMarks.boxName);
    await box.put('coachMarksEnabled', 42);
    await box.put('coachSeen:p1', 'nope');
    await box.put('coachSeen:p2', <Object?>[42, 'settingsSearch']);
    await CoachMarks.init();
    expect(CoachMarks.enabled, isTrue);
    expect(
      CoachMarks.shouldShow(
        CoachMarkRegistry.settingsSearch,
        profileId: 'p1',
        isKids: false,
      ),
      isTrue,
    );
    expect(
      CoachMarks.shouldShow(
        CoachMarkRegistry.settingsSearch,
        profileId: 'p2',
        isKids: false,
      ),
      isFalse,
    );
    await CoachMarks.setEnabled(false);
    CoachMarks.debugResetForTest();
    await CoachMarks.init();
    expect(CoachMarks.enabled, isFalse);
  });

  test('closed box init opens safely, dismiss survives re-init', () async {
    await CoachMarks.init();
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
        isKids: false,
      ),
      isFalse,
    );
  });
}
