// Siklus131 RB4 yuzu: addCustomFont must not overwrite an orphan file in
// sub_fonts/ that no map entry references (leftover from a failed delete or
// a restored map, possibly a hardlink to a file outside the folder).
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
    dir = await Directory.systemTemp.createTemp('siklus131_font');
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

  test('orphan file in sub_fonts is never overwritten by addCustomFont',
      () async {
    final orphan = File('${dir.path}/sub_fonts/custom_Orphan.ttf')
      ..writeAsBytesSync(const [9, 9, 9]);
    final src = File('${dir.path}/Orphan.ttf')..writeAsBytesSync(const [8, 9]);

    expect(
        await SubtitleFontService.instance.addCustomFont(src.path), 'Orphan');
    expect(prefs.customSubtitleFonts, {'Orphan': 'custom_Orphan_2.ttf'});
    expect(orphan.readAsBytesSync(), [9, 9, 9]);
    expect(
      File('${dir.path}/sub_fonts/custom_Orphan_2.ttf').readAsBytesSync(),
      [8, 9],
    );
    expect(await SubtitleFontService.instance.isAvailable('Orphan'), isTrue);
  });

  test('orphan directory or symlink in sub_fonts is stepped around',
      () async {
    await Directory('${dir.path}/sub_fonts/custom_Dir.ttf').create();
    final outside = File('${dir.path}/outside.ttf')
      ..writeAsBytesSync(const [7, 7]);
    await Link('${dir.path}/sub_fonts/custom_Link.ttf').create(outside.path);
    final dirSrc = File('${dir.path}/Dir.ttf')..writeAsBytesSync(const [1]);
    final linkSrc = File('${dir.path}/Link.ttf')..writeAsBytesSync(const [2]);

    expect(await SubtitleFontService.instance.addCustomFont(dirSrc.path),
        'Dir');
    expect(await SubtitleFontService.instance.addCustomFont(linkSrc.path),
        'Link');
    expect(prefs.customSubtitleFonts, {
      'Dir': 'custom_Dir_2.ttf',
      'Link': 'custom_Link_2.ttf',
    });
    expect(
        Directory('${dir.path}/sub_fonts/custom_Dir.ttf').existsSync(), isTrue);
    expect(outside.readAsBytesSync(), [7, 7]);
  });

  test('legit single custom font keeps its exact filename', () async {
    final src = File('${dir.path}/Legit.ttf')..writeAsBytesSync(const [8, 9]);
    expect(
        await SubtitleFontService.instance.addCustomFont(src.path), 'Legit');
    expect(prefs.customSubtitleFonts, {'Legit': 'custom_Legit.ttf'});
    expect(
        File('${dir.path}/sub_fonts/custom_Legit.ttf').existsSync(), isTrue);
  });
}
