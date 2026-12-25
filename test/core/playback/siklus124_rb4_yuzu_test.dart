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
    dir = await Directory.systemTemp.createTemp('siklus124_font');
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
    await File('${dir.path}/outside.ttf').writeAsBytes([1]);
    await File('${dir.path}/sub_fonts/nested/font.ttf').writeAsBytes([1]);
    await File('${dir.path}/sub_fonts/custom_Legit.ttf').writeAsBytes([1]);
    await File('${dir.path}/sub_fonts/..\\outside.ttf').writeAsBytes([1]);
  });

  tearDown(() async {
    await GetIt.instance.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('custom font filename escaping sub_fonts never stages', () async {
    await prefs.setCustomSubtitleFonts({
      'Traversal': '../outside.ttf',
      'Nested': 'nested/font.ttf',
      'Backslash': '..\\outside.ttf',
      'DotDot': '..',
      'Empty': '',
    });
    expect(await stageSubtitleFont('Traversal'), isNull);
    expect(await stageSubtitleFont('Nested'), isNull);
    expect(await stageSubtitleFont('Backslash'), isNull);
    expect(await stageSubtitleFont('DotDot'), isNull);
    expect(await stageSubtitleFont('Empty'), isNull);
  });

  test('legit custom font still stages, unknown stays null', () async {
    await prefs.setCustomSubtitleFonts({'Legit': 'custom_Legit.ttf'});
    expect(
      await stageSubtitleFont('Legit'),
      '${dir.path}/sub_fonts/custom_Legit.ttf',
    );
    expect(await stageSubtitleFont('NoSuchFamily'), isNull);
    expect(await stageSubtitleFont(''), isNull);
  });
}
