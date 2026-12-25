import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/features/home/because_you_prefs.dart';
void main() {
  late Directory dir;
  const a = ProfileId('profile-a');
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('byp154');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed home_rows box default on zero-write', () async {
    final foreign = await Hive.openBox<String>(HomeRowsPrefs.boxName);
    await foreign.put('k', 'v');
    final rev = HomeRowsPrefs.revision.value;
    expect(BecauseYouPrefs.enabledFor(a), isTrue);
    await BecauseYouPrefs.setEnabledFor(a, false);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(HomeRowsPrefs.revision.value, rev);
  });
  test('Object home_rows stored false read, write round-trip', () async {
    final box = await Hive.openBox<Object>(HomeRowsPrefs.boxName);
    await box.put(BecauseYouPrefs.keyFor(a), false);
    expect(BecauseYouPrefs.enabledFor(a), isFalse);
    final rev = HomeRowsPrefs.revision.value;
    await BecauseYouPrefs.setEnabledFor(a, true);
    expect(box.get(BecauseYouPrefs.keyFor(a)), isTrue);
    expect(HomeRowsPrefs.revision.value, rev + 1);
  });
  test('mistyped dynamic default on, overwrite works; closed default',
      () async {
    final box = await Hive.openBox<dynamic>(HomeRowsPrefs.boxName);
    await box.put(BecauseYouPrefs.keyFor(a), 'yes');
    expect(BecauseYouPrefs.enabledFor(a), isTrue);
    await BecauseYouPrefs.setEnabledFor(a, false);
    expect(BecauseYouPrefs.enabledFor(a), isFalse);
    await box.close();
    final rev = HomeRowsPrefs.revision.value;
    expect(BecauseYouPrefs.enabledFor(a), isTrue);
    await BecauseYouPrefs.setEnabledFor(a, true);
    expect(HomeRowsPrefs.revision.value, rev);
  });
}
