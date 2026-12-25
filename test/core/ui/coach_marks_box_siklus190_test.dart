import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/coach_marks.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cm190');
    Hive.init(dir.path);
    CoachMarks.debugResetForTest();
  });
  tearDown(() async {
    CoachMarks.debugResetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed ui_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(CoachMarks.boxName);
    await foreign.put('other', 'x');
    await CoachMarks.init();
    expect(CoachMarks.enabled, isTrue);
    await CoachMarks.setEnabled(false);
    await CoachMarks.dismiss(
      CoachMarkRegistry.settingsSearch,
      profileId: 'p1',
      incognito: false,
    );
    expect(foreign.length, 1);
    expect(foreign.get('other'), 'x');
  });
  test('mistyped coach values default then overwritten', () async {
    final box = await Hive.openBox<dynamic>(CoachMarks.boxName);
    await box.put('coachMarksEnabled', 'yes');
    await box.put('coachSeen:p1', 'bukan-list');
    await CoachMarks.init();
    expect(CoachMarks.enabled, isTrue);
    await CoachMarks.setEnabled(false);
    CoachMarks.debugResetForTest();
    await CoachMarks.init();
    expect(CoachMarks.enabled, isFalse);
    await CoachMarks.dismiss(
      CoachMarkRegistry.settingsSearch,
      profileId: 'p1',
      incognito: false,
    );
    expect(box.get('coachSeen:p1'), ['settingsSearch']);
  });
  test('Object ui_prefs write read overwrite', () async {
    final box = await Hive.openBox<Object>(CoachMarks.boxName);
    await CoachMarks.init();
    await CoachMarks.setEnabled(false);
    await CoachMarks.dismiss(
      CoachMarkRegistry.downloadsLibrary,
      profileId: 'p1',
      incognito: false,
    );
    expect(box.get('coachSeen:p1'), ['downloadsLibrary']);
    CoachMarks.debugResetForTest();
    await CoachMarks.init();
    expect(CoachMarks.enabled, isFalse);
    await CoachMarks.setEnabled(true);
    expect(box.get('coachMarksEnabled'), isTrue);
  });
  test('Object? ui_prefs write read, incognito writes nothing', () async {
    final box = await Hive.openBox<Object?>(CoachMarks.boxName);
    await CoachMarks.init();
    await CoachMarks.dismiss(
      CoachMarkRegistry.settingsSearch,
      profileId: 'p1',
      incognito: true,
    );
    expect(box.length, 0);
    await CoachMarks.dismiss(
      CoachMarkRegistry.settingsSearch,
      profileId: 'p2',
      incognito: false,
    );
    expect(box.get('coachSeen:p2'), ['settingsSearch']);
    expect(box.get('coachSeen:p1'), isNull);
  });
  test('closed ui_prefs init opens as before', () async {
    expect(Hive.isBoxOpen(CoachMarks.boxName), isFalse);
    await CoachMarks.init();
    expect(Hive.isBoxOpen(CoachMarks.boxName), isTrue);
    await CoachMarks.setEnabled(false);
    CoachMarks.debugResetForTest();
    await CoachMarks.init();
    expect(CoachMarks.enabled, isFalse);
  });
}
