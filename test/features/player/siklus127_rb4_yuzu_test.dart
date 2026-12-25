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
    dir = await Directory.systemTemp.createTemp('siklus127_font');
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

  test('sanitized filename collision never overwrites or orphans a font',
      () async {
    const rubik = <int>[1, 2, 3];
    final first = File('${dir.path}/A B.ttf')..writeAsBytesSync(rubik);
    final second = File('${dir.path}/A_B.ttf')
      ..writeAsBytesSync(const [4, 5, 6, 7]);

    expect(await SubtitleFontService.instance.addCustomFont(first.path), 'A B');
    expect(
        await SubtitleFontService.instance.addCustomFont(second.path), 'A_B');

    final map = prefs.customSubtitleFonts;
    expect(map.keys, containsAll(<String>['A B', 'A_B']));
    expect(map['A B'], isNot(map['A_B']));
    final firstFile = File('${dir.path}/sub_fonts/${map['A B']}');
    final secondFile = File('${dir.path}/sub_fonts/${map['A_B']}');
    expect(firstFile.readAsBytesSync(), rubik);
    expect(secondFile.readAsBytesSync(), [4, 5, 6, 7]);

    await SubtitleFontService.instance.removeCustomFont('A B');
    expect(firstFile.existsSync(), isFalse);
    expect(secondFile.existsSync(), isTrue);
    expect(await SubtitleFontService.instance.isAvailable('A_B'), isTrue);
  });

  test('shared filename from a restored map survives removing one family',
      () async {
    final shared = File('${dir.path}/sub_fonts/custom_Shared.ttf')
      ..writeAsBytesSync(
        File('assets/fonts/Rubik-Regular.ttf').readAsBytesSync(),
      );
    await prefs.setCustomSubtitleFonts({
      'One': 'custom_Shared.ttf',
      'Two': 'custom_Shared.ttf',
    });

    await SubtitleFontService.instance.removeCustomFont('One');
    expect(shared.existsSync(), isTrue);
    expect(await SubtitleFontService.instance.isAvailable('Two'), isTrue);

    await SubtitleFontService.instance.removeCustomFont('Two');
    expect(shared.existsSync(), isFalse);
  });

  test('legit single custom font keeps its exact filename', () async {
    final src = File('${dir.path}/Legit.ttf')
      ..writeAsBytesSync(const [8, 9]);
    expect(
        await SubtitleFontService.instance.addCustomFont(src.path), 'Legit');
    expect(prefs.customSubtitleFonts, {'Legit': 'custom_Legit.ttf'});
    expect(
        File('${dir.path}/sub_fonts/custom_Legit.ttf').existsSync(), isTrue);
  });
}
