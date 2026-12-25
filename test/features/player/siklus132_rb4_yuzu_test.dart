// Siklus132 RB4 yuzu: removeCustomFont must never delete a downloaded
// built-in font file that a restored/synced custom-fonts map points at.
// addCustomFont only ever writes custom_<safe>.ttf/.otf, so a map value
// equal to a built-in filename is never a legitimate custom font file.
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
    dir = await Directory.systemTemp.createTemp('siklus132_font');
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

  test('shadow entry removal keeps the downloaded built-in file', () async {
    final builtin = File('${dir.path}/sub_fonts/Roboto-Regular.ttf')
      ..writeAsBytesSync(const [1, 2, 3]);
    await prefs.setCustomSubtitleFonts({'Roboto': 'Roboto-Regular.ttf'});

    await SubtitleFontService.instance.removeCustomFont('Roboto');

    expect(prefs.customSubtitleFonts, isEmpty);
    expect(builtin.existsSync(), isTrue);
    expect(builtin.readAsBytesSync(), [1, 2, 3]);
  });

  test('custom entry pointing at a built-in file keeps that file', () async {
    final builtin = File('${dir.path}/sub_fonts/Poppins-Regular.ttf')
      ..writeAsBytesSync(const [4, 5]);
    await prefs.setCustomSubtitleFonts({'Mine': 'Poppins-Regular.ttf'});

    await SubtitleFontService.instance.removeCustomFont('Mine');

    expect(prefs.customSubtitleFonts, isEmpty);
    expect(builtin.existsSync(), isTrue);
    expect(builtin.readAsBytesSync(), [4, 5]);
  });

  test('legit custom font removal still deletes its file', () async {
    final custom = File('${dir.path}/sub_fonts/custom_Legit.ttf')
      ..writeAsBytesSync(const [8, 9]);
    await prefs.setCustomSubtitleFonts({'Legit': 'custom_Legit.ttf'});

    await SubtitleFontService.instance.removeCustomFont('Legit');

    expect(prefs.customSubtitleFonts, isEmpty);
    expect(custom.existsSync(), isFalse);
  });
}
