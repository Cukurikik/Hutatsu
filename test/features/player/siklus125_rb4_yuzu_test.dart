import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/theme/subtitle_font_service.dart';

void main() {
  late Directory dir;
  late PlaybackPrefs prefs;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = await Directory.systemTemp.createTemp('siklus125_font');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    Hive.init(dir.path);
    await PlaybackPrefs.init();
    prefs = PlaybackPrefs();
    GetIt.instance.registerSingleton<PlaybackPrefs>(prefs);
    await Directory('${dir.path}/sub_fonts/nested').create(recursive: true);
  });

  tearDown(() async {
    SubtitleFontService.instance.resetForTest();
    await GetIt.instance.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('removeCustomFont never deletes outside sub_fonts', () async {
    final outside = File('${dir.path}/outside.ttf')..writeAsBytesSync([1]);
    final nested = File('${dir.path}/sub_fonts/nested/font.ttf')
      ..writeAsBytesSync([1]);
    final backslash = File('${dir.path}/sub_fonts/..\\outside.ttf')
      ..writeAsBytesSync([1]);
    await prefs.setCustomSubtitleFonts({
      'Traversal': '../outside.ttf',
      'Nested': 'nested/font.ttf',
      'Backslash': '..\\outside.ttf',
    });
    await prefs.setSubtitleFont('Traversal');

    await SubtitleFontService.instance.removeCustomFont('Traversal');
    await SubtitleFontService.instance.removeCustomFont('Nested');
    await SubtitleFontService.instance.removeCustomFont('Backslash');

    expect(outside.existsSync(), isTrue);
    expect(nested.existsSync(), isTrue);
    expect(backslash.existsSync(), isTrue);
    expect(prefs.customSubtitleFonts, isEmpty);
    expect(prefs.subtitleFont, '');
  });

  test('escaping custom filename is never available or registered', () async {
    File('${dir.path}/outside.ttf').writeAsBytesSync(
      File('assets/fonts/Rubik-Regular.ttf').readAsBytesSync(),
    );
    await prefs.setCustomSubtitleFonts({'Traversal': '../outside.ttf'});

    expect(
      await SubtitleFontService.instance.isAvailable('Traversal'),
      isFalse,
    );
    expect(await SubtitleFontService.instance.ensure('Traversal'), isFalse);
    await SubtitleFontService.instance.registerCached();
    expect(
      SubtitleFontService.instance.registeredForTest,
      isNot(contains('Traversal')),
    );
  });

  test('legit custom font still works and is deleted on remove', () async {
    final legit = File('${dir.path}/sub_fonts/custom_Legit.ttf')
      ..writeAsBytesSync(
        File('assets/fonts/Rubik-Regular.ttf').readAsBytesSync(),
      );
    await prefs.setCustomSubtitleFonts({'Legit': 'custom_Legit.ttf'});

    expect(await SubtitleFontService.instance.isAvailable('Legit'), isTrue);
    expect(await SubtitleFontService.instance.ensure('Legit'), isTrue);
    expect(SubtitleFontService.instance.registeredForTest, contains('Legit'));

    await SubtitleFontService.instance.removeCustomFont('Legit');
    expect(legit.existsSync(), isFalse);
    expect(prefs.customSubtitleFonts, isEmpty);
  });
}
