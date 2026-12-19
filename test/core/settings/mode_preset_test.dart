import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/settings/mode_preset.dart';

void main() {
  late Directory dir;
  late PlaybackPrefs prefs;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mode_preset');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
    prefs = PlaybackPrefs();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<ModePresetBlock?> apply(
    ModePreset p, {
    bool loaded = true,
    bool kids = false,
    bool incognito = false,
  }) => applyModePreset(
        p,
        prefs,
        identityLoaded: loaded,
        actorIsKids: kids,
        incognito: incognito,
      );

  test('cinema applies highest quality and HD trailer', () async {
    expect(await apply(ModePreset.cinema), isNull);
    expect(prefs.defaultQuality, 'highest');
    expect(prefs.trailerHd, isTrue);
    expect(currentModePreset(prefs), ModePreset.cinema);
  });

  test('saver caps quality and stops autoplay/trailer', () async {
    expect(await apply(ModePreset.saver), isNull);
    expect(prefs.defaultQuality, '480p');
    expect(prefs.autoplayNext, isFalse);
    expect(prefs.autoplayTrailer, isFalse);
    expect(currentModePreset(prefs), ModePreset.saver);
  });

  test('tv preset sets 30s TV seek with seek buttons', () async {
    expect(await apply(ModePreset.tv), isNull);
    expect(prefs.tvSeekSeconds, 30);
    expect(prefs.seekButtons, isTrue);
    expect(currentModePreset(prefs), ModePreset.tv);
  });

  test('kids actor may apply only the kids preset, zero writes else',
      () async {
    expect(await apply(ModePreset.cinema, kids: true),
        ModePresetBlock.kidsActor);
    expect(prefs.defaultQuality, 'auto');
    expect(await apply(ModePreset.kids, kids: true), isNull);
    expect(prefs.autoplayNext, isFalse);
    expect(currentModePreset(prefs), ModePreset.kids);
  });

  test('incognito and unloaded identity write nothing', () async {
    expect(await apply(ModePreset.saver, incognito: true),
        ModePresetBlock.incognito);
    expect(await apply(ModePreset.saver, loaded: false),
        ModePresetBlock.identityNotLoaded);
    expect(prefs.defaultQuality, 'auto');
  });

  test('hand-tuned value stops matching any preset', () async {
    await apply(ModePreset.cinema);
    await prefs.setDefaultQuality('720p');
    expect(currentModePreset(prefs), isNull);
  });
}
