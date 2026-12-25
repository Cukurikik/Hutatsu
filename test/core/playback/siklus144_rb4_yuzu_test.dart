// Siklus144 RB4 yuzu: stageSubtitleFont must judge the entity sitting at
// a font path the same way SubtitleFontService does. A symlink planted in
// sub_fonts/, a FIFO, or a zero-byte leftover is not a font this app
// wrote: staging it hands the native TV player an outside file, a
// blocking pipe, or nothing at all. On the bundled-asset path a dangling
// symlink is worse -- exists() is false, so the asset copy followed the
// link and overwrote the file outside sub_fonts/.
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
    dir = await Directory.systemTemp.createTemp('siklus144_font');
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

  test('custom symlink/FIFO/zero-byte never stages, legit still does',
      () async {
    final outside = File('${dir.path}/outside.ttf')
      ..writeAsBytesSync(const [1, 2, 3]);
    Link('${dir.path}/sub_fonts/custom_Linked.ttf').createSync(outside.path);
    final fifo = '${dir.path}/sub_fonts/custom_Pipe.ttf';
    expect(Process.runSync('mkfifo', [fifo]).exitCode, 0);
    File('${dir.path}/sub_fonts/custom_Empty.ttf').writeAsBytesSync(const []);
    File('${dir.path}/sub_fonts/custom_Legit.ttf')
        .writeAsBytesSync(const [7]);
    // A downloaded built-in behind a symlink is refused the same way.
    Link('${dir.path}/sub_fonts/Roboto-Regular.ttf')
        .createSync(outside.path);
    await prefs.setCustomSubtitleFonts({
      'Linked': 'custom_Linked.ttf',
      'Pipe': 'custom_Pipe.ttf',
      'Empty': 'custom_Empty.ttf',
      'Legit': 'custom_Legit.ttf',
    });

    expect(await stageSubtitleFont('Linked'), isNull);
    expect(await stageSubtitleFont('Pipe'), isNull);
    expect(await stageSubtitleFont('Empty'), isNull);
    expect(await stageSubtitleFont('Roboto'), isNull);
    expect(
      await stageSubtitleFont('Legit'),
      '${dir.path}/sub_fonts/custom_Legit.ttf',
    );
    expect(outside.readAsBytesSync(), [1, 2, 3]);
  });

  test('bundled symlink is refused and never written through', () async {
    final outside = File('${dir.path}/outside.ttf')
      ..writeAsBytesSync(const [4, 5]);
    Link('${dir.path}/sub_fonts/Inter.ttf').createSync(outside.path);
    // Dangling: the copy must not create/overwrite the outside target.
    Link('${dir.path}/sub_fonts/Nunito-Regular.ttf')
        .createSync('${dir.path}/dangling.ttf');

    expect(await stageSubtitleFont('Inter'), isNull);
    expect(await stageSubtitleFont('Nunito'), isNull);
    expect(outside.readAsBytesSync(), [4, 5]);
    expect(File('${dir.path}/dangling.ttf').existsSync(), isFalse);
  });

  test('bundled directory/FIFO refused, zero-byte copy is recopied',
      () async {
    await Directory('${dir.path}/sub_fonts/Inter.ttf').create();
    final fifo = '${dir.path}/sub_fonts/Nunito-Regular.ttf';
    expect(Process.runSync('mkfifo', [fifo]).exitCode, 0);
    File('${dir.path}/sub_fonts/NotoSans-Regular.ttf')
        .writeAsBytesSync(const []);

    expect(await stageSubtitleFont('Inter'), isNull);
    expect(await stageSubtitleFont('Nunito'), isNull);
    final staged = await stageSubtitleFont('Noto Sans');
    expect(staged, '${dir.path}/sub_fonts/NotoSans-Regular.ttf');
    expect(File(staged!).lengthSync(), greaterThan(0));
  });

  test('bundled font still copies once and stages exactly as before',
      () async {
    final staged = await stageSubtitleFont('Inter');
    expect(staged, '${dir.path}/sub_fonts/Inter.ttf');
    expect(File(staged!).lengthSync(), greaterThan(0));
    expect(await stageSubtitleFont('Inter'), staged);
    expect(await stageSubtitleFont('NoSuchFamily'), isNull);
    expect(await stageSubtitleFont(''), isNull);
  });
}
