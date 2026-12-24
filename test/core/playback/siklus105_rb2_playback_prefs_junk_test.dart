import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';

// Siklus105 RB2 lime: junk-typed values inside a legitimately
// open 'playback_prefs' box (legacy/hand-edited/backup) must
// fail closed to each getter's default instead of crashing
// synchronous settings/player reads with a cast TypeError.
// Privacy opt-outs are the exception: junk stays opted out.
void main() {
  late Directory tempDir;
  late Box box;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('playback105_test');
    Hive.init(tempDir.path);
    box = await Hive.openBox(PlaybackPrefs.boxName);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('junk bool/string/num values fall back to defaults', () async {
    await box.putAll({
      'autoplayNext': 'yes',
      'defaultQuality': 720,
      'seekSeconds': 'ten',
      'defaultSpeed': true,
      'qualityBadges': 'on',
    });
    final prefs = PlaybackPrefs();
    expect(prefs.autoplayNext, isTrue);
    expect(prefs.defaultQuality, 'auto');
    expect(prefs.seekSeconds, 10);
    expect(prefs.defaultSpeed, 1.0);
    expect(prefs.qualityBadges, isTrue);
  });

  test('junk list value and junk elements fail closed', () async {
    await box.put('playerInfoFields', 'resolution');
    expect(PlaybackPrefs().playerInfoFields, isEmpty);
    await box.put('playerInfoFields', ['resolution', 7, true, 'source']);
    expect(PlaybackPrefs().playerInfoFields, ['resolution', 'source']);
  });

  test('privacy opt-out junk stays opted out, never default-open',
      () async {
    await box.putAll({'analyticsOptOut': 'junk'});
    final prefs = PlaybackPrefs();
    expect(prefs.analyticsOptOut, isTrue);
    // Crashlytics opt-out moved to CrashlyticsOptOut
    // (privacy_prefs) on main; junk there stays opted out too.
    final privacy = await Hive.openBox(CrashlyticsOptOut.boxName);
    await privacy.put('crashlytics_opt_out', 1);
    CrashlyticsOptOut.resetForTest();
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isTrue);
    CrashlyticsOptOut.resetForTest();
  });

  test('valid values round-trip untouched, junk overwritten by setter',
      () async {
    final prefs = PlaybackPrefs();
    await prefs.setDefaultQuality('720p');
    await prefs.setAutoplayNext(false);
    await prefs.setSeekSeconds(15);
    await prefs.setPlayerInfoFields(['resolution']);
    expect(prefs.defaultQuality, '720p');
    expect(prefs.autoplayNext, isFalse);
    expect(prefs.seekSeconds, 15);
    expect(prefs.playerInfoFields, ['resolution']);
    await box.put('autoplayNext', 'junk');
    expect(prefs.autoplayNext, isTrue);
    await prefs.setAutoplayNext(false);
    expect(prefs.autoplayNext, isFalse);
  });
}
