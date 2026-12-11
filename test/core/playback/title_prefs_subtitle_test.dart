import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('title_prefs_sub_test');
    Hive.init(tempDir.path);
    await TitlePrefsStore.init();
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('native language codes remain usable by every player', () async {
    final store = TitlePrefsStore();
    await store.setSubtitleChoice(SourceId('stremio'), ShowUrl('show'), 'eng');
    expect(store.subtitleChoice(SourceId('stremio'), ShowUrl('show')), 'en');
    await store.setSubtitleChoice(SourceId('stremio'), ShowUrl('show'), 'pt-BR');
    expect(store.subtitleChoice(SourceId('stremio'), ShowUrl('show')), 'pt');
    await store.setSubtitleChoice(SourceId('stremio'), ShowUrl('show'), 'und');
    expect(store.subtitleChoice(SourceId('stremio'), ShowUrl('show')), 'pt');
    await store.setSubtitleChoice(SourceId('stremio'), ShowUrl('show'), '');
    expect(store.subtitleChoice(SourceId('stremio'), ShowUrl('show')), isNull);
  });

  test('all players respect incognito when saving subtitle choices', () async {
    final store = TitlePrefsStore();
    await store.setSubtitleChoice(SourceId('stremio'), ShowUrl('show'), 'en');
    IncognitoMode.notifier.value = true;
    try {
      await store.setSubtitleChoice(SourceId('stremio'), ShowUrl('show'), 'off');
      expect(store.subtitleChoice(SourceId('stremio'), ShowUrl('show')), 'en');
    } finally {
      IncognitoMode.notifier.value = false;
    }
  });

  test('remembered subtitle choice is returned per show', () async {
    final store = TitlePrefsStore();
    expect(store.subtitleChoice(SourceId('anilist'), ShowUrl('show-1')), isNull);

    await store.setSubtitleChoice(SourceId('anilist'), ShowUrl('show-1'), 'hi');
    expect(store.subtitleChoice(SourceId('anilist'), ShowUrl('show-1')), 'hi');

    // Other shows and sources are unaffected.
    expect(store.subtitleChoice(SourceId('anilist'), ShowUrl('show-2')), isNull);
    expect(store.subtitleChoice(SourceId('tmdb'), ShowUrl('show-1')), isNull);

    // 'off' is a real choice, not an empty value.
    await store.setSubtitleChoice(SourceId('anilist'), ShowUrl('show-1'), 'off');
    expect(store.subtitleChoice(SourceId('anilist'), ShowUrl('show-1')), 'off');
  });
}
