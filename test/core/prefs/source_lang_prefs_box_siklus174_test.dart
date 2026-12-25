import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/prefs/source_lang_prefs.dart';
void main() {
  late Directory dir;
  late LangPrefs prefs;
  var notified = 0;
  setUp(() async { dir = await Directory.systemTemp.createTemp('lang174'); Hive.init(dir.path); prefs = LangPrefs('lang174_box'); notified = 0; prefs.addListener(() => notified++); });
  tearDown(() async { prefs.dispose(); await Hive.close(); await dir.delete(recursive: true); });
  test('foreign int box defaults zero-write no notify', () async {
    final foreign = await Hive.openBox<int>('lang174_box');
    await foreign.put('k', 7);
    expect(prefs.enabled, isNull);
    await prefs.setEnabled({'en', 'id'});
    expect(foreign.length, 1); expect(foreign.get('k'), 7);
    expect(notified, 0);
  });
  test('mistyped dynamic defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>('lang174_box');
    await box.put('enabledLangs', 'junk');
    expect(prefs.enabled, isNull);
    await prefs.setEnabled({'en'});
    expect(prefs.enabled, {'en'});
    expect(notified, 1);
  });
  test('dynamic empty set distinct from null', () async {
    await Hive.openBox<dynamic>('lang174_box');
    expect(prefs.enabled, isNull);
    await prefs.setEnabled(<String>{});
    expect(prefs.enabled, isEmpty);
  });
  test('Object box read write round-trip', () async {
    final box = await Hive.openBox<Object>('lang174_box');
    await prefs.setEnabled({'ja', 'en'});
    expect(box.get('enabledLangs'), isA<List>());
    expect(prefs.enabled, {'ja', 'en'});
    expect(notified, 1);
  });
  test('Object? box read write round-trip', () async {
    final box = await Hive.openBox<Object?>('lang174_box');
    await prefs.setEnabled({'id'});
    expect(box.get('enabledLangs'), isA<List>());
    expect(prefs.enabled, {'id'});
    expect(notified, 1);
  });
  test('closed box defaults no notify', () async {
    expect(prefs.enabled, isNull);
    await prefs.setEnabled({'en'});
    expect(notified, 0);
  });
}
