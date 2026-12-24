// S123 jarum123: lastTracker spasi-tepi/kosong dari box
// tidak pernah match displayName persis di my_list_screen
// — restore tracker terakhir mati diam-diam permanen.
// Normalisasi trim fail-closed: kosong/spasi-saja null,
// spasi-tepi jadi nama sah, simpan bentuk rusak ikut
// dinormalisasi/dihapus; nama sah utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_switch_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum123');
    Hive.init(dir.path);
    await TrackerSwitchPrefs.init();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('jarum123: lastTracker rusak ternormalisasi fail-closed', () async {
    final box = Hive.box(TrackerSwitchPrefs.boxName);
    for (final bad in ['', '   ']) {
      await box.put('lastTracker', bad);
      expect(TrackerSwitchPrefs.lastTracker(), isNull);
    }
    await box.put('lastTracker', ' AniList ');
    expect(TrackerSwitchPrefs.lastTracker(), 'AniList');
    await TrackerSwitchPrefs.saveLastTracker('  Simkl ');
    expect(box.get('lastTracker'), 'Simkl');
    await TrackerSwitchPrefs.saveLastTracker('   ');
    expect(box.get('lastTracker'), isNull);
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    expect(TrackerSwitchPrefs.lastTracker(), 'AniList');
  });
}
