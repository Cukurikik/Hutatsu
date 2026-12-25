import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/prefs/source_lang_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('lang171');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int lang box defaults zero-write', () async {
    final foreign = await Hive.openBox<int>('lang171');
    await foreign.put('k', 7);
    final prefs = LangPrefs('lang171');
    expect(prefs.enabled, isNull);
    await prefs.setEnabled({'en'});
    expect(prefs.enabled, isNull);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign bool lang box defaults zero-write', () async {
    final foreign = await Hive.openBox<bool>('lang171');
    await foreign.put('enabledLangs', true);
    final prefs = LangPrefs('lang171');
    expect(prefs.enabled, isNull);
    await prefs.setEnabled({'id'});
    expect(foreign.length, 1);
    expect(foreign.get('enabledLangs'), isTrue);
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>('lang171');
    await box.put('enabledLangs', 'en');
    final prefs = LangPrefs('lang171');
    expect(prefs.enabled, isNull);
    await prefs.setEnabled({'en', 'id'});
    expect(prefs.enabled, {'en', 'id'});
    await prefs.setEnabled({});
    expect(prefs.enabled, isEmpty);
  });
  test('Object lang box read write round-trip', () async {
    await Hive.openBox<Object>('lang171');
    final prefs = LangPrefs('lang171');
    expect(prefs.enabled, isNull);
    await prefs.setEnabled({'ja'});
    expect(prefs.enabled, {'ja'});
  });
  test('Object? lang box read write round-trip', () async {
    await Hive.openBox<Object?>('lang171');
    final prefs = LangPrefs('lang171');
    await prefs.setEnabled({'ko'});
    expect(prefs.enabled, {'ko'});
  });
}
