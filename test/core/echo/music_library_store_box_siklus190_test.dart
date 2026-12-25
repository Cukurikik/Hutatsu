import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/echo/music_library_store.dart';
EchoTrack _track(String id) => EchoTrack(
  extensionKey: 'repo@ext',
  id: id,
  title: 'Lagu $id',
  artists: const ['Artis'],
  trackJson: const {},
);
void main() {
  late Directory dir;
  late MusicLibraryStore store;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ml190');
    Hive.init(dir.path);
    store = MusicLibraryStore(profileId: () => 'default');
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed music_library fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(MusicLibraryStore.boxName);
    await foreign.put('other', 7);
    await MusicLibraryStore.init();
    expect(store.favorites, isEmpty);
    expect(store.history, isEmpty);
    expect(store.playlists, isEmpty);
    expect(store.downloads, isEmpty);
    await store.toggleFavorite(_track('1'));
    await store.recordHistory(_track('1'), incognito: false);
    await store.createPlaylist('Favoritku');
    await store.clearHistory();
    expect(store.favorites, isEmpty);
    expect(store.playlists, isEmpty);
    expect(foreign.length, 1);
    expect(foreign.get('other'), 7);
  });
  test('mistyped music values default then overwritten', () async {
    final box = await Hive.openBox<dynamic>(MusicLibraryStore.boxName);
    await box.put('favorites:default', 123);
    await box.put('history:default', 'bukan-json');
    await box.put('playlists:default', 42);
    expect(store.favorites, isEmpty);
    expect(store.history, isEmpty);
    expect(store.playlists, isEmpty);
    await store.toggleFavorite(_track('1'));
    expect(store.favorites.map((r) => r.id), ['1']);
    await store.recordHistory(_track('2'), incognito: false);
    expect(store.history.map((r) => r.id), ['2']);
    final playlist = await store.createPlaylist('Favoritku');
    expect(playlist, isNotNull);
    expect(store.playlists.single.name, 'Favoritku');
  });
  test('Object music_library write read delete', () async {
    await Hive.openBox<Object>(MusicLibraryStore.boxName);
    await store.toggleFavorite(_track('1'));
    expect(store.favorites.map((r) => r.id), ['1']);
    await store.removeFavorite(store.favorites.single);
    expect(store.favorites, isEmpty);
    final playlist = await store.createPlaylist('Favoritku');
    await store.addToPlaylist(playlist!.id, _track('2'));
    expect(store.playlists.single.tracks.map((r) => r.id), ['2']);
    await store.deletePlaylist(playlist.id);
    expect(store.playlists, isEmpty);
  });
  test('Object? music_library write read, incognito not recorded', () async {
    await Hive.openBox<Object?>(MusicLibraryStore.boxName);
    await store.recordHistory(_track('1'), incognito: true);
    expect(store.history, isEmpty);
    await store.recordHistory(_track('1'), incognito: false);
    expect(store.history.map((r) => r.id), ['1']);
    await store.clearHistory();
    expect(store.history, isEmpty);
  });
  test('closed music_library default then init opens as before', () async {
    expect(store.favorites, isEmpty);
    expect(store.playlists, isEmpty);
    await MusicLibraryStore.init();
    expect(Hive.isBoxOpen(MusicLibraryStore.boxName), isTrue);
    await store.toggleFavorite(_track('1'));
    expect(store.favorites.map((r) => r.id), ['1']);
  });
}
