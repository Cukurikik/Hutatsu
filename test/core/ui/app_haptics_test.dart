import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/ui/app_haptics.dart';

void main() {
  late List<HapticKind> fired;
  late DateTime now;
  late HapticIntensity intensity;
  late AppHaptics haptics;

  setUp(() {
    fired = [];
    now = DateTime(2026, 12, 19, 16);
    intensity = HapticIntensity.full;
    haptics = AppHaptics(
      intensity: () => intensity,
      sink: fired.add,
      clock: () => now,
    );
  });

  void advance(int ms) => now = now.add(Duration(milliseconds: ms));

  test('full reproduces legacy kinds exactly', () {
    haptics.fire(HapticKind.selection);
    advance(100);
    haptics.fire(HapticKind.light);
    advance(100);
    haptics.fire(HapticKind.medium);
    expect(fired, [
      HapticKind.selection,
      HapticKind.light,
      HapticKind.medium,
    ]);
  });

  test('off silences everything', () {
    intensity = HapticIntensity.off;
    for (final k in HapticKind.values) {
      haptics.fire(k);
      advance(100);
    }
    expect(fired, isEmpty);
  });

  test('light downgrades one step', () {
    intensity = HapticIntensity.light;
    haptics.fire(HapticKind.medium);
    advance(100);
    haptics.fire(HapticKind.light);
    advance(100);
    haptics.fire(HapticKind.selection);
    expect(fired, [
      HapticKind.light,
      HapticKind.selection,
      HapticKind.selection,
    ]);
  });

  test('rapid repeats of one kind collapse, other kinds still fire', () {
    haptics.fire(HapticKind.light);
    advance(10);
    haptics.fire(HapticKind.light);
    advance(10);
    haptics.fire(HapticKind.medium);
    advance(40);
    haptics.fire(HapticKind.light);
    expect(fired, [
      HapticKind.light,
      HapticKind.medium,
      HapticKind.light,
    ]);
  });

  test('parse fails closed to full; cycle covers all', () {
    expect(HapticIntensity.parse('off'), HapticIntensity.off);
    expect(HapticIntensity.parse('bogus'), HapticIntensity.full);
    expect(HapticIntensity.parse(null), HapticIntensity.full);
    expect(HapticIntensity.off.next, HapticIntensity.light);
    expect(HapticIntensity.light.next, HapticIntensity.full);
    expect(HapticIntensity.full.next, HapticIntensity.off);
  });

  test('stored intensity is honoured via the real prefs box', () async {
    final dir = await Directory.systemTemp.createTemp('haptics_prefs');
    Hive.init(dir.path);
    await PlaybackPrefs.init();
    try {
      final prefs = PlaybackPrefs();
      final seen = <HapticKind>[];
      final real = AppHaptics(sink: seen.add, clock: () => now);
      await prefs.setHapticIntensity('off');
      real.fire(HapticKind.medium);
      expect(seen, isEmpty);
      await prefs.setHapticIntensity('light');
      advance(100);
      real.fire(HapticKind.medium);
      expect(seen, [HapticKind.light]);
    } finally {
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });
}
