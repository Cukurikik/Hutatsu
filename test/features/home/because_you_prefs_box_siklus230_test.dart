import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/features/home/because_you_prefs.dart';

void main() {
  group('BecauseYouPrefs box guard siklus230', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('by_prefs230');
      Hive.init(dir.path);
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('foreign typed box: default on, write inert, box intact', () async {
      final foreign = await Hive.openBox<String>(HomeRowsPrefs.boxName);
      await foreign.put('keep', 'v');
      final rev = HomeRowsPrefs.revision.value;
      expect(BecauseYouPrefs.enabledFor(kDefaultProfileId), isTrue);
      await BecauseYouPrefs.setEnabledFor(kDefaultProfileId, false);
      expect(foreign.get('keep'), 'v');
      expect(foreign.length, 1);
      expect(HomeRowsPrefs.revision.value, rev);
    });

    test('closed box: default on, write inert', () async {
      final rev = HomeRowsPrefs.revision.value;
      expect(BecauseYouPrefs.enabledFor(kDefaultProfileId), isTrue);
      await BecauseYouPrefs.setEnabledFor(kDefaultProfileId, false);
      expect(HomeRowsPrefs.revision.value, rev);
    });

    test('valid box round-trips and bumps revision', () async {
      await HomeRowsPrefs.init();
      final rev = HomeRowsPrefs.revision.value;
      expect(BecauseYouPrefs.enabledFor(kDefaultProfileId), isTrue);
      await BecauseYouPrefs.setEnabledFor(kDefaultProfileId, false);
      expect(BecauseYouPrefs.enabledFor(kDefaultProfileId), isFalse);
      expect(HomeRowsPrefs.revision.value, rev + 1);
      await BecauseYouPrefs.setEnabledFor(kDefaultProfileId, true);
      expect(BecauseYouPrefs.enabledFor(kDefaultProfileId), isTrue);
    });
  });
}
