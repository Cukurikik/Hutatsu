import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_switch_prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('tracker249');
    Hive.init(tmp.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('Box<String> sah: save+lastTracker round-trip', () async {
    await Hive.openBox<String>(TrackerSwitchPrefs.boxName);
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    expect(TrackerSwitchPrefs.lastTracker(), 'AniList');
    await TrackerSwitchPrefs.saveLastTracker(null);
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
  });

  test('Box<Object?> sah: save+lastTracker round-trip', () async {
    await Hive.openBox<Object?>(TrackerSwitchPrefs.boxName);
    await TrackerSwitchPrefs.saveLastTracker('Simkl');
    expect(TrackerSwitchPrefs.lastTracker(), 'Simkl');
  });

  test('box asing bool: null + zero-write utuh', () async {
    final box = await Hive.openBox<bool>(TrackerSwitchPrefs.boxName);
    await box.put('lain', true);
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    await TrackerSwitchPrefs.saveLastTracker(null);
    expect(box.get('lain'), isTrue);
    expect(box.length, 1);
  });

  test('box asing int: null tanpa throw, utuh', () async {
    final box = await Hive.openBox<int>(TrackerSwitchPrefs.boxName);
    await box.put('lain', 7);
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    expect(box.get('lain'), 7);
    expect(box.length, 1);
  });

  test('box tertutup: null tanpa throw', () async {
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
  });
}
