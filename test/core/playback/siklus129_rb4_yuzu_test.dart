import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/subtitle_font_stage.dart';

void main() {
  late Directory dir;
  late PlaybackPrefs prefs;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = await Directory.systemTemp.createTemp('siklus129_font');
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
    await File('${dir.path}/sub_fonts/custom_Shadow.ttf').writeAsBytes([1]);
    await File('${dir.path}/sub_fonts/custom_Legit.ttf').writeAsBytes([1]);
  });

  tearDown(() async {
    await GetIt.instance.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('restored shadow entry never stages over a bundled family', () async {
    await prefs.setCustomSubtitleFonts({
      'Roboto': 'custom_Shadow.ttf',
      'Poppins': 'custom_Shadow.ttf',
    });
    // No downloaded Roboto-Regular.ttf / Poppins-Regular.ttf on disk:
    // the shadow file must not stand in for the bundled family.
    expect(await stageSubtitleFont('Roboto'), isNull);
    expect(await stageSubtitleFont('Poppins'), isNull);
    // Once the real download exists it stages, shadow still ignored.
    await File('${dir.path}/sub_fonts/Roboto-Regular.ttf').writeAsBytes([1]);
    expect(
      await stageSubtitleFont('Roboto'),
      '${dir.path}/sub_fonts/Roboto-Regular.ttf',
    );
  });

  test('legit custom family still stages', () async {
    await prefs.setCustomSubtitleFonts({'Legit': 'custom_Legit.ttf'});
    expect(
      await stageSubtitleFont('Legit'),
      '${dir.path}/sub_fonts/custom_Legit.ttf',
    );
    expect(await stageSubtitleFont('NoSuchFamily'), isNull);
  });
}
