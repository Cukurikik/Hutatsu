// Siklus146 RB4 yuzu: the copied custom-font extension must follow the
// container magic, not the picked filename. Siklus141 stopped a .ttc
// collection being mislabelled .ttf, but only when the picked name was
// honest: a collection renamed to .ttf (or an OTTO font named .ttf, or a
// TrueType font named .otf) is still copied under the wrong extension,
// and libass / the native TV player judge the file by name as well as
// magic. Bytes with no recognised magic keep the picked extension.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/theme/subtitle_font_service.dart';

/// Minimal sfnt with one 'name' table; table offsets absolute from [base].
Uint8List _sfnt(String family, {int base = 0, List<int>? magic}) {
  final storage = <int>[];
  for (final unit in family.codeUnits) {
    storage.addAll([(unit >> 8) & 0xFF, unit & 0xFF]);
  }
  final rec = <int>[
    0, 3, 0, 1, 0x04, 0x09, 0, 16,
    (storage.length >> 8) & 0xFF, storage.length & 0xFF, 0, 0,
  ];
  final nameTable = <int>[0, 0, 0, 1, 0, 18, ...rec, ...storage];
  final nameOffset = base + 12 + 16;
  return Uint8List.fromList([
    ...(magic ?? const [0, 1, 0, 0]), 0, 1, 0, 0, 0, 0, 0, 0,
    0x6E, 0x61, 0x6D, 0x65, 0, 0, 0, 0,
    (nameOffset >> 24) & 0xFF, (nameOffset >> 16) & 0xFF,
    (nameOffset >> 8) & 0xFF, nameOffset & 0xFF,
    (nameTable.length >> 24) & 0xFF, (nameTable.length >> 16) & 0xFF,
    (nameTable.length >> 8) & 0xFF, nameTable.length & 0xFF,
    ...nameTable,
  ]);
}

/// One-font TrueType Collection wrapping [_sfnt] at offset 16.
Uint8List _ttc(String family) => Uint8List.fromList([
      0x74, 0x74, 0x63, 0x66, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 16,
      ..._sfnt(family, base: 16),
    ]);

void main() {
  late Directory dir;
  late PlaybackPrefs prefs;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = await Directory.systemTemp.createTemp('siklus146_font');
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

  test('a collection renamed .ttf is copied as .ttc', () async {
    final src = '${dir.path}/renamed.ttf';
    File(src).writeAsBytesSync(_ttc('Renamed Collection'));

    final family = await SubtitleFontService.instance.addCustomFont(src);

    expect(family, 'Renamed Collection');
    expect(prefs.customSubtitleFonts,
        {'Renamed Collection': 'custom_Renamed_Collection.ttc'});
    expect(
        File('${dir.path}/sub_fonts/custom_Renamed_Collection.ttc')
            .existsSync(),
        isTrue);
  });

  test('an OTTO font named .ttf is copied as .otf', () async {
    final src = '${dir.path}/cff.ttf';
    File(src).writeAsBytesSync(
        _sfnt('Cff Family', magic: 'OTTO'.codeUnits));

    final family = await SubtitleFontService.instance.addCustomFont(src);

    expect(family, 'Cff Family');
    expect(prefs.customSubtitleFonts,
        {'Cff Family': 'custom_Cff_Family.otf'});
  });

  test('a TrueType font named .otf is copied as .ttf', () async {
    final src = '${dir.path}/plain.otf';
    File(src).writeAsBytesSync(_sfnt('Plain Family'));

    final family = await SubtitleFontService.instance.addCustomFont(src);

    expect(family, 'Plain Family');
    expect(prefs.customSubtitleFonts,
        {'Plain Family': 'custom_Plain_Family.ttf'});
  });
}
