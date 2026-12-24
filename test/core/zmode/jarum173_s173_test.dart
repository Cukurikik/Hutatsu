import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';

void main() {
  late Directory dir;
  late MetadataProviderPrefs prefs;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum173');
    Hive.init(dir.path);
    prefs = await MetadataProviderPrefs.open();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('jarum173 mistyped titleLanguage fails closed, seed can recover',
      () async {
    final box = Hive.box(MetadataProviderPrefs.boxName);
    await box.put('titleLanguage', 42);
    expect(prefs.titleLanguage, TitleLanguage.romaji);
    expect(prefs.titleLanguageChosen, isFalse);
    await prefs.seedTitleLanguage(TitleLanguage.english);
    expect(prefs.titleLanguage, TitleLanguage.english);
    expect(prefs.titleLanguageChosen, isTrue);
  });

  test('jarum173 unknown titleLanguage is not a deliberate choice', () async {
    final box = Hive.box(MetadataProviderPrefs.boxName);
    await box.put('titleLanguage', 'klingon');
    expect(prefs.titleLanguage, TitleLanguage.romaji);
    expect(prefs.titleLanguageChosen, isFalse);
    await prefs.setTitleLanguage(TitleLanguage.romaji);
    expect(box.get('titleLanguage'), 'romaji');
    expect(prefs.titleLanguageChosen, isTrue);
  });

  test('jarum173 valid titleLanguage preserved exactly', () async {
    final box = Hive.box(MetadataProviderPrefs.boxName);
    for (final lang in TitleLanguage.values) {
      await box.put('titleLanguage', lang.name);
      expect(prefs.titleLanguage, lang);
      expect(prefs.titleLanguageChosen, isTrue);
    }
  });
}
