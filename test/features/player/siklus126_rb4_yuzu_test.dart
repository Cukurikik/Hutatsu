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
    dir = await Directory.systemTemp.createTemp('siklus126_font');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    Hive.init(dir.path);
    await PlaybackPrefs.init();
    prefs = PlaybackPrefs();
    GetIt.instance.registerSingleton<PlaybackPrefs>(prefs);
    await Directory('${dir.path}/sub_fonts').create(recursive: true);
  });

  tearDown(() async {
    SubtitleFontService.instance.resetForTest();
    await GetIt.instance.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('symlinked custom font is never available, registered, or deleted',
      () async {
    final outside = File('${dir.path}/outside.ttf')
      ..writeAsBytesSync(
        File('assets/fonts/Rubik-Regular.ttf').readAsBytesSync(),
      );
    final link = Link('${dir.path}/sub_fonts/custom_Link.ttf')
      ..createSync(outside.path);
    await prefs.setCustomSubtitleFonts({'Linked': 'custom_Link.ttf'});

    expect(await SubtitleFontService.instance.isAvailable('Linked'), isFalse);
    expect(await SubtitleFontService.instance.ensure('Linked'), isFalse);
    await SubtitleFontService.instance.registerCached();
    expect(
      SubtitleFontService.instance.registeredForTest,
      isNot(contains('Linked')),
    );

    await SubtitleFontService.instance.removeCustomFont('Linked');
    expect(outside.existsSync(), isTrue);
    expect(link.existsSync(), isTrue);
    expect(prefs.customSubtitleFonts, isEmpty);
  });

  test('legit regular custom font still works and is deleted on remove',
      () async {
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
