// Siklus135 RB4 yuzu: a non-regular entity (FIFO, directory) sitting at a
// built-in font's cache path is not a font this service wrote. The read
// paths already refuse it, but ensure() fell through to the download and
// then writeAsBytes onto that path: a FIFO blocks forever waiting for a
// reader, a directory throws only after the fetch. ensure must refuse
// before downloading, exactly as it already does for a symlink.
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
    dir = await Directory.systemTemp.createTemp('siklus135_font');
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

  test('FIFO at built-in cache path: ensure refuses, never blocks',
      () async {
    final fifo = '${dir.path}/sub_fonts/Roboto-Regular.ttf';
    final made = Process.runSync('mkfifo', [fifo]);
    expect(made.exitCode, 0, reason: 'mkfifo: ${made.stderr}');

    expect(await SubtitleFontService.instance.isAvailable('Roboto'), isFalse);
    // Refusal must come before any download: with a working network the
    // fetched bytes would be written onto the FIFO and block forever.
    var attempts = 0;
    final ok = await HttpOverrides.runZoned(
      () => SubtitleFontService.instance
          .ensure('Roboto')
          .timeout(const Duration(seconds: 10)),
      createHttpClient: (_) {
        attempts++;
        throw const SocketException('offline');
      },
    );
    expect(ok, isFalse);
    expect(attempts, 0);

    await SubtitleFontService.instance.registerCached();
    expect(
      SubtitleFontService.instance.registeredForTest,
      isNot(contains('Roboto')),
    );
  });

  test('directory at built-in cache path: ensure refuses', () async {
    await Directory('${dir.path}/sub_fonts/Rubik-Regular.ttf').create();

    expect(await SubtitleFontService.instance.isAvailable('Rubik'), isFalse);
    var attempts = 0;
    final ok = await HttpOverrides.runZoned(
      () => SubtitleFontService.instance
          .ensure('Rubik')
          .timeout(const Duration(seconds: 10)),
      createHttpClient: (_) {
        attempts++;
        throw const SocketException('offline');
      },
    );
    expect(ok, isFalse);
    expect(attempts, 0);
  });

  test('regular non-empty cached fonts still work exactly as before',
      () async {
    final real = File('assets/fonts/Rubik-Regular.ttf').readAsBytesSync();
    File('${dir.path}/sub_fonts/Roboto-Regular.ttf').writeAsBytesSync(real);
    File('${dir.path}/sub_fonts/custom_Legit.ttf').writeAsBytesSync(real);
    await prefs.setCustomSubtitleFonts({'Legit': 'custom_Legit.ttf'});

    expect(await SubtitleFontService.instance.isAvailable('Roboto'), isTrue);
    expect(await SubtitleFontService.instance.ensure('Roboto'), isTrue);
    expect(await SubtitleFontService.instance.ensure('Legit'), isTrue);
  });
}
