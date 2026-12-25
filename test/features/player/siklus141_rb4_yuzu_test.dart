// Siklus141 RB4 yuzu: a TrueType Collection picked as a plain .ttc file
// must be addable end to end. The service already accepts the ttcf magic
// and the family parser reads the collection since siklus140, but the
// style-sheet picker only allowed .ttf/.otf, so the usual CJK packaging
// could not be picked at all; the stem fallback kept the '.ttc' suffix in
// the family name, and the copied file was mislabelled '.ttf'. Plain
// .ttf/.otf adds keep their exact behaviour.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/theme/subtitle_font_service.dart';

/// Minimal sfnt with one 'name' table; table offsets absolute from [base].
Uint8List _sfnt(String family, {int base = 0}) {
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
    0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0,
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
    dir = await Directory.systemTemp.createTemp('siklus141_font');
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

  test('picker allows picking a .ttc collection', () {
    final source =
        File('lib/features/player/player_sheets_style.dart').readAsStringSync();
    expect(source, contains("allowedExtensions: const ['ttf', 'otf', 'ttc']"));
  });

  test('a picked .ttc keeps its extension and family', () async {
    final src = '${dir.path}/NotoSansCJK.ttc';
    File(src).writeAsBytesSync(_ttc('Noto Sans CJK JP'));

    final family = await SubtitleFontService.instance.addCustomFont(src);

    expect(family, 'Noto Sans CJK JP');
    expect(prefs.customSubtitleFonts,
        {'Noto Sans CJK JP': 'custom_Noto_Sans_CJK_JP.ttc'});
    expect(
        File('${dir.path}/sub_fonts/custom_Noto_Sans_CJK_JP.ttc').existsSync(),
        isTrue);
    expect(
        await SubtitleFontService.instance.isAvailable('Noto Sans CJK JP'),
        isTrue);
  });

  test('unreadable .ttc falls back to the stem without the suffix', () async {
    final src = '${dir.path}/My Collection.ttc';
    File(src).writeAsBytesSync([0x74, 0x74, 0x63, 0x66, 0, 1, 0, 0]);

    final family = await SubtitleFontService.instance.addCustomFont(src);

    expect(family, 'My Collection');
    expect(prefs.customSubtitleFonts,
        {'My Collection': 'custom_My_Collection.ttc'});
  });

  test('plain .ttf add is unchanged', () async {
    final src = '${dir.path}/pick.ttf';
    File(src).writeAsBytesSync(
        File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync());

    final family = await SubtitleFontService.instance.addCustomFont(src);

    expect(family, 'Roboto Flex');
    expect(prefs.customSubtitleFonts,
        {'Roboto Flex': 'custom_Roboto_Flex.ttf'});
  });
}
