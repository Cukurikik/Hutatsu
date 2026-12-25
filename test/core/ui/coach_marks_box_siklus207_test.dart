import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/coach_marks.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('coach_marks207');
    Hive.init(dir.path);
    CoachMarks.debugResetForTest();
  });
  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('foreign typed box init defaults and writes are zero-write',
      () async {
    final foreign = await Hive.openBox<String>(CoachMarks.boxName);
    await foreign.put('coachMarksEnabled', 'no');
    await CoachMarks.init();
    expect(CoachMarks.enabled, isTrue);
    await CoachMarks.setEnabled(false);
    await CoachMarks.dismiss(
      CoachMarkRegistry.settingsSearch,
      profileId: 'p1',
      incognito: false,
    );
    expect(foreign.get('coachMarksEnabled'), 'no');
    expect(foreign.containsKey('coachSeen:p1'), isFalse);
  });

  test('Object? and Object boxes stay readable and writable', () async {
    final nullable = await Hive.openBox<Object?>(CoachMarks.boxName);
    await nullable.put('coachMarksEnabled', false);
    await CoachMarks.init();
    expect(CoachMarks.enabled, isFalse);
    await CoachMarks.setEnabled(true);
    expect(nullable.get('coachMarksEnabled'), isTrue);
    await CoachMarks.dismiss(
      CoachMarkRegistry.settingsSearch,
      profileId: 'p1',
      incognito: false,
    );
    expect(nullable.get('coachSeen:p1'), ['settingsSearch']);
    await nullable.close();
    final object = await Hive.openBox<Object>(CoachMarks.boxName);
    CoachMarks.debugResetForTest();
    await CoachMarks.init();
    expect(CoachMarks.enabled, isTrue);
    await CoachMarks.setEnabled(false);
    expect(object.get('coachMarksEnabled'), isFalse);
  });

  test('mistyped values read as defaults then explicit write overwrites',
      () async {
    final box = await Hive.openBox<dynamic>(CoachMarks.boxName);
    await box.put('coachMarksEnabled', 'yes');
    await box.put('coachSeen:p1', 'settingsSearch');
    await CoachMarks.init();
    expect(CoachMarks.enabled, isTrue);
    await CoachMarks.setEnabled(false);
    expect(box.get('coachMarksEnabled'), isFalse);
    await CoachMarks.dismiss(
      CoachMarkRegistry.settingsSearch,
      profileId: 'p1',
      incognito: false,
    );
    expect(box.get('coachSeen:p1'), ['settingsSearch']);
  });

  test('incognito dismiss writes nothing to a valid box', () async {
    final box = await Hive.openBox<dynamic>(CoachMarks.boxName);
    await CoachMarks.init();
    await CoachMarks.dismiss(
      CoachMarkRegistry.settingsSearch,
      profileId: 'p1',
      incognito: true,
    );
    expect(box.containsKey('coachSeen:p1'), isFalse);
  });
}
