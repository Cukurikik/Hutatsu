import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/playback/tv_track_helpers.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ux15_track_memory');
    Hive.init(tempDir.path);
    await TitlePrefsStore.init();
    IncognitoMode.notifier.value = false;
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  const src = SourceId('src');
  const show = ShowUrl('https://example.test/show/1?token=secret');

  test('audio memory is per series and key carries no raw URL/token',
      () async {
    final store = TitlePrefsStore();
    await store.setAudioTrack(src, show, 'ja|Japanese');
    expect(store.audioTrack(src, show), 'ja|Japanese');
    expect(
      store.audioTrack(src, const ShowUrl('https://example.test/show/2')),
      isNull,
    );
    final keys = Hive.box<Map>(TitlePrefsStore.boxName).keys.join(' ');
    expect(keys.contains('example.test'), isFalse);
    expect(keys.contains('secret'), isFalse);
  });

  test('incognito persists neither audio nor subtitle memory', () async {
    final store = TitlePrefsStore();
    await store.setAudioTrack(src, show, 'ja|Japanese');
    await store.setSubtitleChoice(src, show, 'en');
    IncognitoMode.notifier.value = true;
    await store.setAudioTrack(src, show, 'en|English');
    await store.setSubtitleChoice(src, show, 'off');
    IncognitoMode.notifier.value = false;
    expect(store.audioTrack(src, show), 'ja|Japanese');
    expect(store.subtitleChoice(src, show), 'en');
  });

  test('closed gate (Kids / identity not loaded) reads and writes nothing',
      () async {
    var allowed = true;
    final store = TitlePrefsStore(trackMemoryAllowed: () => allowed);
    await store.setAudioTrack(src, show, 'ja|Japanese');
    await store.setSubtitleChoice(src, show, 'en');
    allowed = false;
    expect(store.audioTrack(src, show), isNull);
    expect(store.subtitleChoice(src, show), isNull);
    await store.setAudioTrack(src, show, 'en|English');
    await store.setSubtitleChoice(src, show, 'off');
    allowed = true;
    expect(store.audioTrack(src, show), 'ja|Japanese');
    expect(store.subtitleChoice(src, show), 'en');
  });

  test('memory is scoped per profile', () async {
    var profile = const ProfileId('default');
    final store = TitlePrefsStore(currentProfileId: () => profile);
    await store.setAudioTrack(src, show, 'ja|Japanese');
    await store.setSubtitleChoice(src, show, 'en');
    profile = const ProfileId('profile-b');
    expect(store.audioTrack(src, show), isNull);
    expect(store.subtitleChoice(src, show), isNull);
    await store.setAudioTrack(src, show, 'en|English');
    profile = const ProfileId('default');
    expect(store.audioTrack(src, show), 'ja|Japanese');
    expect(store.subtitleChoice(src, show), 'en');
  });

  test('default profile still reads pre-UX15 legacy row, others do not',
      () async {
    await Hive.box<Map>(TitlePrefsStore.boxName).put('src::$show', {
      'audioTrack': 'hi|Hindi',
      'subtitleChoice': 'hi',
    });
    expect(TitlePrefsStore().audioTrack(src, show), 'hi|Hindi');
    expect(TitlePrefsStore().subtitleChoice(src, show), 'hi');
    final other = TitlePrefsStore(
      currentProfileId: () => const ProfileId('profile-b'),
    );
    expect(other.audioTrack(src, show), isNull);
    expect(other.subtitleChoice(src, show), isNull);
  });

  test('cleared subtitle choice does not resurrect the legacy row', () async {
    await Hive.box<Map>(TitlePrefsStore.boxName).put('src::$show', {
      'subtitleChoice': 'hi',
    });
    final store = TitlePrefsStore();
    await store.setSubtitleChoice(src, show, '');
    expect(store.subtitleChoice(src, show), isNull);
  });

  test('URI-shaped audio pref is never stored', () async {
    final store = TitlePrefsStore();
    await store.setAudioTrack(src, show, 'https://cdn.test/a.m3u8?sig=x');
    expect(store.audioTrack(src, show), isNull);
  });

  group('pickRememberedAudioTrack', () {
    const tracks = [
      TvTrack(id: EntityId('0:0'), language: 'en', label: 'English 5.1'),
      TvTrack(id: EntityId('0:1'), language: 'en', label: 'English Stereo'),
      TvTrack(id: EntityId('0:2'), language: 'jpn', label: 'Japanese'),
    ];

    test('exact label beats same-language first track', () {
      expect(
        pickRememberedAudioTrack(tracks, 'en|English Stereo')?.id,
        '0:1',
      );
    });

    test('falls back to language, incl. legacy language-only and iso3', () {
      expect(pickRememberedAudioTrack(tracks, 'ja|Gone')?.id, '0:2');
      expect(pickRememberedAudioTrack(tracks, 'jpn')?.id, '0:2');
    });

    test('no memory / no match / no tracks is null', () {
      expect(pickRememberedAudioTrack(tracks, null), isNull);
      expect(pickRememberedAudioTrack(tracks, ''), isNull);
      expect(pickRememberedAudioTrack(tracks, 'fr|French'), isNull);
      expect(pickRememberedAudioTrack(const [], 'en|English'), isNull);
    });

    test('tvAudioPrefKey mirrors the phone language|label shape', () {
      expect(tvAudioPrefKey(tracks[2]), 'jpn|Japanese');
    });
  });
}
