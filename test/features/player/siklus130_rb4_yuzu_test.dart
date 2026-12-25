// Siklus130 RB4 yuzu: the subtitle font picker must not list a restored
// custom-font entry that shadows a built-in family as a second row.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/features/player/player_sheets_style.dart';

void main() {
  late Directory dir;
  late PlaybackPrefs prefs;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = await Directory.systemTemp.createTemp('siklus130_font');
    Hive.init(dir.path);
    await PlaybackPrefs.init();
    prefs = PlaybackPrefs();
    GetIt.instance.registerSingleton<PlaybackPrefs>(prefs);
  });

  tearDown(() async {
    await GetIt.instance.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('picker custom rows hide restored built-in shadow entries', () async {
    await prefs.setCustomSubtitleFonts({
      'Roboto': 'custom_Shadow.ttf',
      'Poppins': 'custom_Shadow.ttf',
      '': 'custom_Shadow.ttf',
      'Legit': 'custom_Legit.ttf',
    });
    final state = SubtitleStyleSheetState();
    expect(state.customFonts, {'Legit': 'custom_Legit.ttf'});
    // The stored map itself is left alone; only the picker rows filter.
    expect(prefs.customSubtitleFonts.keys,
        containsAll(['Roboto', 'Poppins', '', 'Legit']));
  });

  test('picker custom rows keep legit custom families exactly', () async {
    await prefs.setCustomSubtitleFonts({
      'Legit': 'custom_Legit.ttf',
      'Roboto (2)': 'custom_Roboto2.ttf',
    });
    final state = SubtitleStyleSheetState();
    expect(state.customFonts, {
      'Legit': 'custom_Legit.ttf',
      'Roboto (2)': 'custom_Roboto2.ttf',
    });
  });
}
