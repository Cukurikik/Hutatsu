// Siklus133 RB4 yuzu: a restored/synced custom-fonts map value equal to a
// downloaded built-in filename must not alias that built-in file as a
// custom font on the read paths (isAvailable/ensure/registerCached).
// addCustomFont only ever writes custom_<safe>.ttf/.otf; siklus132 already
// protected removeCustomFont, this pins the read side.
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
    dir = await Directory.systemTemp.createTemp('siklus133_font');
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

  test('custom entry pointing at a built-in file is not that custom font',
      () async {
    File('${dir.path}/sub_fonts/Poppins-Regular.ttf')
        .writeAsBytesSync(realFont());
    await prefs.setCustomSubtitleFonts({'Mine': 'Poppins-Regular.ttf'});

    expect(await SubtitleFontService.instance.isAvailable('Mine'), isFalse);
    expect(await SubtitleFontService.instance.ensure('Mine'), isFalse);

    await SubtitleFontService.instance.registerCached();
    expect(
      SubtitleFontService.instance.registeredForTest,
      isNot(contains('Mine')),
    );
    // The downloaded built-in itself still registers under its own name.
    expect(
      SubtitleFontService.instance.registeredForTest,
      contains('Poppins'),
    );
  });

  test('legit custom font and downloaded built-in still work', () async {
    File('${dir.path}/sub_fonts/Roboto-Regular.ttf')
        .writeAsBytesSync(realFont());
    File('${dir.path}/sub_fonts/custom_Legit.ttf')
        .writeAsBytesSync(realFont());
    await prefs.setCustomSubtitleFonts({'Legit': 'custom_Legit.ttf'});

    expect(await SubtitleFontService.instance.isAvailable('Legit'), isTrue);
    expect(await SubtitleFontService.instance.ensure('Legit'), isTrue);
    expect(await SubtitleFontService.instance.isAvailable('Roboto'), isTrue);

    await SubtitleFontService.instance.registerCached();
    expect(
      SubtitleFontService.instance.registeredForTest,
      containsAll(<String>['Roboto', 'Legit']),
    );
  });
}
