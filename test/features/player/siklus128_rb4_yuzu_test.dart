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
    dir = await Directory.systemTemp.createTemp('siklus128_font');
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

  test('restored map cannot shadow a built-in family with a custom file',
      () async {
    File('${dir.path}/sub_fonts/custom_Shadow.ttf')
        .writeAsBytesSync(realFont());
    await prefs.setCustomSubtitleFonts({
      'Roboto': 'custom_Shadow.ttf',
      'Inter': 'custom_Shadow.ttf',
    });

    // No downloaded Roboto-Regular.ttf exists, so Roboto is not available:
    // the shadow entry must not stand in for the built-in file.
    expect(await SubtitleFontService.instance.isAvailable('Roboto'), isFalse);

    await SubtitleFontService.instance.registerCached();
    expect(
      SubtitleFontService.instance.registeredForTest,
      isNot(contains('Roboto')),
    );
    expect(
      SubtitleFontService.instance.registeredForTest,
      isNot(contains('Inter')),
    );
  });

  test('legit downloaded built-in and legit custom font still work', () async {
    File('${dir.path}/sub_fonts/Roboto-Regular.ttf')
        .writeAsBytesSync(realFont());
    File('${dir.path}/sub_fonts/custom_Legit.ttf')
        .writeAsBytesSync(realFont());
    await prefs.setCustomSubtitleFonts({'Legit': 'custom_Legit.ttf'});

    expect(await SubtitleFontService.instance.isAvailable('Roboto'), isTrue);
    expect(await SubtitleFontService.instance.isAvailable('Legit'), isTrue);

    await SubtitleFontService.instance.registerCached();
    expect(
      SubtitleFontService.instance.registeredForTest,
      containsAll(<String>['Roboto', 'Legit']),
    );
  });
}
