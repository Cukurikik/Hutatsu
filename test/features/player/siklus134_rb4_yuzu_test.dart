// Siklus134 RB4 yuzu: a zero-byte cached font file (interrupted download
// or copy write) must not count as an available font. addCustomFont
// refuses an empty source and ensure refuses an empty download response,
// but a cached empty file passed existsSync everywhere: isAvailable true,
// ensure built-in returned true without re-downloading, ensure custom
// true, registerCached tried to register nothing.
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
    dir = await Directory.systemTemp.createTemp('siklus134_font');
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

  List<int> realFont() =>
      File('assets/fonts/Rubik-Regular.ttf').readAsBytesSync();

  test('zero-byte cached built-in and custom files are not available',
      () async {
    File('${dir.path}/sub_fonts/Roboto-Regular.ttf').writeAsBytesSync([]);
    File('${dir.path}/sub_fonts/custom_Mine.ttf').writeAsBytesSync([]);
    await prefs.setCustomSubtitleFonts({'Mine': 'custom_Mine.ttf'});

    expect(await SubtitleFontService.instance.isAvailable('Roboto'), isFalse);
    expect(await SubtitleFontService.instance.isAvailable('Mine'), isFalse);
    expect(await SubtitleFontService.instance.ensure('Mine'), isFalse);

    await SubtitleFontService.instance.registerCached();
    expect(
      SubtitleFontService.instance.registeredForTest,
      isNot(contains(anyOf('Roboto', 'Mine'))),
    );
  });

  test('non-empty cached built-in and custom fonts still work', () async {
    File('${dir.path}/sub_fonts/Roboto-Regular.ttf')
        .writeAsBytesSync(realFont());
    File('${dir.path}/sub_fonts/custom_Legit.ttf')
        .writeAsBytesSync(realFont());
    await prefs.setCustomSubtitleFonts({'Legit': 'custom_Legit.ttf'});

    expect(await SubtitleFontService.instance.isAvailable('Roboto'), isTrue);
    expect(await SubtitleFontService.instance.isAvailable('Legit'), isTrue);
    expect(await SubtitleFontService.instance.ensure('Legit'), isTrue);
    expect(await SubtitleFontService.instance.ensure('Roboto'), isTrue);

    await SubtitleFontService.instance.registerCached();
    expect(
      SubtitleFontService.instance.registeredForTest,
      containsAll(<String>['Roboto', 'Legit']),
    );
  });
}
