// Siklus145 RB4 yuzu: stageSubtitleFont must judge what it stages the
// same way SubtitleFontService does. A bundled copy left corrupt but
// non-empty (wrong magic, or a cut-short write that kept its magic) was
// staged as-is forever, never recopied from the asset. A restored custom
// entry aliasing a downloaded built-in's filename was staged here even
// though the service refuses that alias everywhere else.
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
    dir = await Directory.systemTemp.createTemp('siklus145_font');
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
    await GetIt.instance.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  bool hasFontMagic(List<int> b) =>
      b.length >= 4 &&
      ((b[0] == 0 && b[1] == 1 && b[2] == 0 && b[3] == 0) ||
          String.fromCharCodes(b.sublist(0, 4)) == 'OTTO' ||
          String.fromCharCodes(b.sublist(0, 4)) == 'ttcf' ||
          String.fromCharCodes(b.sublist(0, 4)) == 'true');

  test('corrupt non-empty bundled copy is recopied from the asset',
      () async {
    // Wrong magic entirely (an error page / garbage left at the path).
    File('${dir.path}/sub_fonts/Inter.ttf')
        .writeAsBytesSync('NOPE not a font at all'.codeUnits);
    // Cut-short write: valid magic, almost no font behind it.
    File('${dir.path}/sub_fonts/Nunito-Regular.ttf')
        .writeAsBytesSync(const [0, 1, 0, 0, 0, 0]);

    final inter = await stageSubtitleFont('Inter');
    expect(inter, '${dir.path}/sub_fonts/Inter.ttf');
    final interBytes = File(inter!).readAsBytesSync();
    expect(hasFontMagic(interBytes), isTrue);
    expect(interBytes.length, greaterThan(1024));

    final nunito = await stageSubtitleFont('Nunito');
    expect(nunito, '${dir.path}/sub_fonts/Nunito-Regular.ttf');
    final nunitoBytes = File(nunito!).readAsBytesSync();
    expect(hasFontMagic(nunitoBytes), isTrue);
    expect(nunitoBytes.length, greaterThan(1024));
  });

  test('custom alias to a built-in filename never stages, legit does',
      () async {
    File('${dir.path}/sub_fonts/Poppins-Regular.ttf')
        .writeAsBytesSync(const [0, 1, 0, 0, 9, 9, 9]);
    File('${dir.path}/sub_fonts/custom_Legit.ttf')
        .writeAsBytesSync(const [7]);
    await prefs.setCustomSubtitleFonts({
      'Mine': 'Poppins-Regular.ttf',
      'Legit': 'custom_Legit.ttf',
    });

    expect(await stageSubtitleFont('Mine'), isNull);
    // The built-in itself still stages its own downloaded file.
    expect(
      await stageSubtitleFont('Poppins'),
      '${dir.path}/sub_fonts/Poppins-Regular.ttf',
    );
    expect(
      await stageSubtitleFont('Legit'),
      '${dir.path}/sub_fonts/custom_Legit.ttf',
    );
    expect(await stageSubtitleFont('NoSuchFamily'), isNull);
    expect(await stageSubtitleFont(''), isNull);
  });
}
