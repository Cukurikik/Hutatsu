import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus87 RB2 lime: junk rows / closed box in title_prefs must fail
// closed instead of crashing player/detail callers.
void main() {
  late Directory tempDir;
  final src = SourceId('src');
  final show = ShowUrl('show-1');

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('title_prefs87_test');
    Hive.init(tempDir.path);
    await TitlePrefsStore.init();
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  Future<void> overwriteRow(Map<dynamic, dynamic> row) async {
    final box = Hive.box<Map>(TitlePrefsStore.boxName);
    await box.put(box.keys.first, row);
  }

  test('non-string keys in a junk row are ignored, fields survive',
      () async {
    final store = TitlePrefsStore();
    await store.setCategory(src, show, 'dub');
    await overwriteRow(<dynamic, dynamic>{
      1: 'junk',
      'category': 'dub',
      'quality': '720p',
      'speed': 1.5,
      'favorite': true,
      'sourceLabel': 'Server A',
    });
    expect(store.category(src, show), 'dub');
    expect(store.quality(src, show), '720p');
    expect(store.speed(src, show), 1.5);
    expect(store.isFavorite(src, show), isTrue);
    expect(store.sourceLabel(src, show), 'Server A');
    // A later write keeps the readable fields.
    await store.setQuality(src, show, '1080p');
    expect(store.category(src, show), 'dub');
    expect(store.quality(src, show), '1080p');
  });

  test('junk speed values read as null, sane speed survives', () async {
    final store = TitlePrefsStore();
    await store.setCategory(src, show, 'sub');
    for (final junk in <Object?>[
      double.nan,
      double.infinity,
      -1.0,
      0,
      99.0,
      'fast',
    ]) {
      await overwriteRow(<dynamic, dynamic>{'speed': junk});
      expect(store.speed(src, show), isNull, reason: 'junk=$junk');
    }
    await overwriteRow(<dynamic, dynamic>{'speed': 2});
    expect(store.speed(src, show), 2.0);
  });

  test('setSpeed with junk rate is inert', () async {
    final store = TitlePrefsStore();
    await store.setSpeed(src, show, 1.25);
    expect(store.speed(src, show), 1.25);
    for (final junk in [double.nan, double.infinity, -2.0, 0.0, 99.0]) {
      await store.setSpeed(src, show, junk);
      expect(store.speed(src, show), 1.25, reason: 'junk=$junk');
    }
  });

  test('closed box reads fail closed, writes inert, values survive',
      () async {
    final store = TitlePrefsStore();
    await store.setCategory(src, show, 'dub');
    await store.setSpeed(src, show, 1.5);
    await Hive.box<Map>(TitlePrefsStore.boxName).close();
    expect(store.category(src, show), isNull);
    expect(store.quality(src, show), isNull);
    expect(store.speed(src, show), isNull);
    expect(store.isFavorite(src, show), isFalse);
    expect(store.sourceLabel(src, show), isNull);
    expect(store.subtitleChoice(src, show), isNull);
    expect(store.audioTrack(src, show), isNull);
    await store.setCategory(src, show, 'sub');
    await store.setQuality(src, show, '480p');
    await store.setSpeed(src, show, 2.0);
    await store.toggleFavorite(src, show);
    await TitlePrefsStore.init();
    expect(store.category(src, show), 'dub');
    expect(store.speed(src, show), 1.5);
    expect(store.isFavorite(src, show), isFalse);
  });

  test('sane round trip unchanged', () async {
    final store = TitlePrefsStore();
    await store.setCategory(src, show, 'dub');
    await store.setQuality(src, show, '1080p');
    await store.setSpeed(src, show, 0.75);
    await store.setSourceLabel(src, show, 'Server B');
    expect(await store.toggleFavorite(src, show), isTrue);
    expect(store.category(src, show), 'dub');
    expect(store.quality(src, show), '1080p');
    expect(store.speed(src, show), 0.75);
    expect(store.sourceLabel(src, show), 'Server B');
    expect(store.isFavorite(src, show), isTrue);
  });
}
