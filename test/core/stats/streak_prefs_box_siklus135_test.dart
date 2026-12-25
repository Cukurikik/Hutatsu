import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/stats/streak_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('streak135');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed ui_prefs fails closed, zero writes, box intact',
      () async {
    final foreign = await Hive.openBox<String>(StreakPrefs.boxName);
    final key = StreakPrefs.keyFor('owner-a', kDefaultProfileId);
    await foreign.put(key, 'false');
    final before = StreakPrefs.revision.value;
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(foreign.get(key), 'false');
    expect(StreakPrefs.revision.value, before);
  });

  test('Object ui_prefs is read and written', () async {
    final box = await Hive.openBox<Object>(StreakPrefs.boxName);
    await box.put(
        StreakPrefs.keyFor('owner-a', kDefaultProfileId), false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isFalse);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, true);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
  });

  test('closed ui_prefs reads default, set opens and persists', () async {
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isFalse);
  });
}
