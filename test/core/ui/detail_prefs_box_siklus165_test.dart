import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/detail_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('detail165');
    Hive.init(dir.path);
    DetailPrefs.reverseEpisodesDefault = false;
  });
  tearDown(() async {
    DetailPrefs.reverseEpisodesDefault = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String ui_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(DetailPrefs.boxName);
    await foreign.put('k', 'v');
    DetailPrefs.reverseEpisodesDefault = true;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isFalse);
    // Semantik siklus126: in-memory berlaku, box asing zero-write.
    await DetailPrefs.setReverseEpisodesDefault(true);
    expect(DetailPrefs.reverseEpisodesDefault, isTrue);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int ui_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(DetailPrefs.boxName);
    await foreign.put('k', 7);
    DetailPrefs.reverseEpisodesDefault = true;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isFalse);
    await DetailPrefs.setReverseEpisodesDefault(true);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>(DetailPrefs.boxName);
    await box.put('reverseEpisodesDefault', 'yes');
    DetailPrefs.reverseEpisodesDefault = true;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isFalse);
    await DetailPrefs.setReverseEpisodesDefault(true);
    DetailPrefs.reverseEpisodesDefault = false;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isTrue);
  });
  test('Object ui_prefs read write round-trip', () async {
    await Hive.openBox<Object>(DetailPrefs.boxName);
    await DetailPrefs.setReverseEpisodesDefault(true);
    DetailPrefs.reverseEpisodesDefault = false;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isTrue);
  });
  test('Object? ui_prefs read write round-trip', () async {
    await Hive.openBox<Object?>(DetailPrefs.boxName);
    await DetailPrefs.setReverseEpisodesDefault(true);
    DetailPrefs.reverseEpisodesDefault = false;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isTrue);
    await DetailPrefs.setReverseEpisodesDefault(false);
    DetailPrefs.reverseEpisodesDefault = true;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isFalse);
  });
}
