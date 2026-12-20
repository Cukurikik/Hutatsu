// Regression (audit R6): download-on-demand subtitle/UI fonts pointed at a
// placeholder host that can never resolve, so every non-bundled pick failed
// silently and fell back to the default. The source must be the font files
// tracked in this app's own public repo, and every offered family must map
// to a real filename under it. No network in this test: the URL shape and
// the cached-file path are what regressed.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart'
    show kBundledSubtitleFonts;
import 'package:hutatsu/core/playback/tv_track_helpers.dart'
    show subtitleFontAsset, subtitleFontFileName;
import 'package:hutatsu/features/player/subtitle_font_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('download source', () {
    test('is the public repo assets/fonts over https, never a placeholder',
        () {
      final uri = Uri.parse(SubtitleFontService.downloadBase);
      expect(uri.scheme, 'https');
      expect(uri.host, 'raw.githubusercontent.com');
      expect(uri.path, '/Cukurikik/Hutatsu/main/assets/fonts/');
      expect(SubtitleFontService.downloadBase, isNot(contains('.invalid')));
    });

    test('every offered family maps to a file; non-bundled ones download',
        () {
      for (final family in kBundledSubtitleFonts) {
        if (family.isEmpty) continue; // Default
        final fname = subtitleFontFileName(family);
        expect(fname, isNotNull, reason: '$family has no filename');
        expect(fname, endsWith('.ttf'));
        if (!SubtitleFontService.bundled.contains(family)) {
          final url = '${SubtitleFontService.downloadBase}$fname';
          expect(Uri.parse(url).host, isNot(endsWith('.invalid')),
              reason: '$family would download from a dead host');
        }
      }
    });

    test('bundled families match pubspec and have an asset path', () {
      // Inter, Nunito and Noto Sans are registered in pubspec flutter:fonts.
      expect(SubtitleFontService.bundled, {'Inter', 'Nunito', 'Noto Sans'});
      for (final family in SubtitleFontService.bundled) {
        expect(subtitleFontAsset(family), isNotNull,
            reason: '$family is bundled but cannot be staged from assets');
      }
      for (final family in kBundledSubtitleFonts) {
        if (family.isEmpty ||
            SubtitleFontService.bundled.contains(family)) {
          continue;
        }
        expect(subtitleFontAsset(family), isNull,
            reason: '$family is download-on-demand, not an APK asset');
      }
    });
  });

  group('ensure/isAvailable without network', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('font_service');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => dir.path,
      );
    });

    tearDown(() async {
      SubtitleFontService.instance.resetForTest();
      await dir.delete(recursive: true);
    });

    test('Default and bundled families are available immediately', () async {
      final svc = SubtitleFontService.instance;
      expect(await svc.isAvailable(''), isTrue);
      expect(await svc.ensure(''), isTrue);
      for (final family in SubtitleFontService.bundled) {
        expect(await svc.isAvailable(family), isTrue, reason: family);
        expect(await svc.ensure(family), isTrue, reason: family);
      }
    });

    test('unknown family is unavailable and ensure fails honestly', () async {
      final svc = SubtitleFontService.instance;
      expect(await svc.isAvailable('No Such Family'), isFalse);
      expect(await svc.ensure('No Such Family'), isFalse);
    });

    test('a cached download is used as-is, no fetch needed', () async {
      final svc = SubtitleFontService.instance;
      expect(await svc.isAvailable('Rubik'), isFalse);
      final fontsDir = Directory('${dir.path}/sub_fonts');
      await fontsDir.create(recursive: true);
      // Bytes need not be a real font here: registration failure is
      // best-effort inside the service; availability is about the file.
      await File('${fontsDir.path}/Rubik-Regular.ttf')
          .writeAsBytes([0, 1, 2, 3]);
      svc.resetForTest();
      expect(await svc.isAvailable('Rubik'), isTrue);
      expect(await svc.ensure('Rubik'), isTrue);
    });
  });
}
