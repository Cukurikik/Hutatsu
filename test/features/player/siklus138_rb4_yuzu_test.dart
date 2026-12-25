// Siklus138 RB4 yuzu: concurrent addCustomFont() calls for the same family
// must renumber exactly like sequential adds. addCustomFont reads the taken
// family names and used filenames before awaiting the file copy and the
// prefs write, so overlapping adds (a double-tap on the style sheet, two
// overlapping callers) both pass the taken check, both return the same
// family name, the second map entry overwrites the first, and one copied
// file is orphaned -- a font the user added silently disappears. Sequential
// adds and concurrent different-family adds behave exactly as before.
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
    dir = await Directory.systemTemp.createTemp('siklus138_font');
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

  String source(String name, String asset) {
    final src = '${dir.path}/$name';
    File(src).writeAsBytesSync(File(asset).readAsBytesSync());
    return src;
  }

  test('concurrent adds of one family renumber like sequential adds',
      () async {
    // Roboto-Regular.ttf carries the family 'Roboto Flex' in its name table.
    final sources = [
      for (var i = 0; i < 4; i++)
        source('pick$i.ttf', 'assets/fonts/Roboto-Regular.ttf'),
    ];

    final families = await Future.wait([
      for (final src in sources)
        SubtitleFontService.instance
            .addCustomFont(src)
            .timeout(const Duration(seconds: 10)),
    ]);

    expect(families.toSet(), {
      'Roboto Flex',
      'Roboto Flex (2)',
      'Roboto Flex (3)',
      'Roboto Flex (4)',
    });
    expect(prefs.customSubtitleFonts.length, 4);
    expect(prefs.customSubtitleFonts.values.toSet().length, 4);
    for (final entry in prefs.customSubtitleFonts.entries) {
      expect(
        File('${dir.path}/sub_fonts/${entry.value}').existsSync(),
        isTrue,
        reason: entry.key,
      );
      expect(
        await SubtitleFontService.instance.isAvailable(entry.key),
        isTrue,
        reason: entry.key,
      );
    }
  });

  test('sequential adds of one family still renumber', () async {
    final first = await SubtitleFontService.instance
        .addCustomFont(source('a.ttf', 'assets/fonts/Roboto-Regular.ttf'));
    final second = await SubtitleFontService.instance
        .addCustomFont(source('b.ttf', 'assets/fonts/Roboto-Regular.ttf'));

    expect(first, 'Roboto Flex');
    expect(second, 'Roboto Flex (2)');
    expect(prefs.customSubtitleFonts.length, 2);
  });

  test('concurrent adds of different families both land', () async {
    final families = await Future.wait([
      SubtitleFontService.instance
          .addCustomFont(source('a.ttf', 'assets/fonts/Roboto-Regular.ttf')),
      SubtitleFontService.instance
          .addCustomFont(source('b.ttf', 'assets/fonts/Lato-Regular.ttf')),
    ]);

    expect(families[0], 'Roboto Flex');
    expect(families[1], isNotNull);
    expect(families[1], isNot('Roboto Flex'));
    expect(prefs.customSubtitleFonts.length, 2);
  });
}
