import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  const src = SourceId('src');
  const show = ShowUrl('https://example.test/show/1');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('title195');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed title_prefs fails closed zero-write', () async {
    final box = await Hive.openBox<int>(TitlePrefsStore.boxName);
    await box.put('other', 7);
    await TitlePrefsStore.init();
    final store = TitlePrefsStore();
    expect(store.category(src, show), isNull);
    expect(store.quality(src, show), isNull);
    expect(store.speed(src, show), isNull);
    expect(store.isFavorite(src, show), isFalse);
    await store.setCategory(src, show, 'sub');
    await store.setQuality(src, show, '1080p');
    expect(await store.purgeProfile(kDefaultProfileId), 0);
    expect(box.length, 1);
    expect(box.get('other'), 7);
  });

  test('mistyped row defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(TitlePrefsStore.boxName);
    final store = TitlePrefsStore();
    await store.setCategory(src, show, 'sub');
    await box.put(box.keys.first, 'corrupt');
    expect(store.category(src, show), isNull);
    await store.setCategory(src, show, 'dub');
    expect(store.category(src, show), 'dub');
  });

  test('Object title_prefs read write delete', () async {
    await Hive.openBox<Object>(TitlePrefsStore.boxName);
    final store = TitlePrefsStore();
    await store.setCategory(src, show, 'sub');
    await store.setSpeed(src, show, 1.5);
    expect(store.category(src, show), 'sub');
    expect(store.speed(src, show), 1.5);
    expect(await store.purgeProfile(kDefaultProfileId), 1);
    expect(store.category(src, show), isNull);
  });

  test('Object? title_prefs read write', () async {
    await Hive.openBox<Object?>(TitlePrefsStore.boxName);
    final store = TitlePrefsStore();
    await store.setQuality(src, show, '720p');
    expect(store.quality(src, show), '720p');
    expect(await store.toggleFavorite(src, show), isTrue);
    expect(store.isFavorite(src, show), isTrue);
  });

  test('closed title_prefs opens as before and persists', () async {
    await TitlePrefsStore.init();
    final store = TitlePrefsStore();
    await store.setCategory(src, show, 'sub');
    await Hive.box<Map>(TitlePrefsStore.boxName).close();
    await TitlePrefsStore.init();
    expect(store.category(src, show), 'sub');
  });
}
