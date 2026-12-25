import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/echo/music_library_store.dart';

// Siklus256: MusicLibraryStore read its box with a plain
// `Hive.box(boxName)` (dynamic). When `music_library` was already
// open under a foreign value type, every read/write threw
// HiveError instead of failing closed to an empty library.
// The stored values are String JSON, so dynamic / Object? /
// Object / String boxes are legitimate containers; anything else
// must read empty, write nothing, and leave the foreign box
// untouched.
void main() {
  late Directory dir;
  late MusicLibraryStore store;

  const track = EchoTrack(
    extensionKey: 'repo@ext',
    id: '1',
    title: 'Lagu',
    artists: ['Artis'],
    trackJson: {},
  );

  final favoritesJson = jsonEncode([
    const MusicTrackRef(
      extensionKey: 'repo@ext',
      id: '9',
      title: 'Seed',
    ).toJson(),
  ]);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('music_library_box256');
    Hive.init(dir.path);
    store = MusicLibraryStore(profileId: () => 'default');
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> expectRoundTrip() async {
    expect(store.favorites.map((r) => r.id), ['9']);
    await store.toggleFavorite(track);
    expect(store.favorites.map((r) => r.id), containsAll(['9', '1']));
    await store.recordHistory(track, incognito: false);
    expect(store.history.map((r) => r.id), ['1']);
    final playlist = await store.createPlaylist('Favoritku');
    expect(playlist, isNotNull);
    expect(store.playlists.single.name, 'Favoritku');
  }

  test('dynamic box round-trips', () async {
    final box = await Hive.openBox<dynamic>(MusicLibraryStore.boxName);
    await box.put('favorites:default', favoritesJson);
    await expectRoundTrip();
  });

  test('Object? box round-trips', () async {
    final box = await Hive.openBox<Object?>(MusicLibraryStore.boxName);
    await box.put('favorites:default', favoritesJson);
    await expectRoundTrip();
  });

  test('Object box round-trips', () async {
    final box = await Hive.openBox<Object>(MusicLibraryStore.boxName);
    await box.put('favorites:default', favoritesJson);
    await expectRoundTrip();
  });

  test('String box round-trips (stored values are String JSON)', () async {
    final box = await Hive.openBox<String>(MusicLibraryStore.boxName);
    await box.put('favorites:default', favoritesJson);
    await expectRoundTrip();
  });

  Future<void> expectForeignFailClosed<T>(T keep) async {
    final foreign = await Hive.openBox<T>(MusicLibraryStore.boxName);
    await foreign.put('keep', keep);
    expect(store.favorites, isEmpty);
    expect(store.history, isEmpty);
    expect(store.downloads, isEmpty);
    expect(store.playlists, isEmpty);
    expect(store.isFavorite(track), isFalse);
    await store.toggleFavorite(track);
    await store.recordHistory(track, incognito: false);
    await store.clearHistory();
    expect(await store.createPlaylist('Favoritku'), isNull);
    await store.deletePlaylist('pl-x');
    expect(store.favorites, isEmpty);
    expect(store.playlists, isEmpty);
    // Zero-write: the foreign box is byte-for-byte untouched.
    expect(foreign.length, 1);
    expect(foreign.get('keep'), keep);
  }

  test('foreign Box<int> fails closed, zero-write', () async {
    await expectForeignFailClosed<int>(7);
  });

  test('foreign Box<bool> fails closed, zero-write', () async {
    await expectForeignFailClosed<bool>(true);
  });

  test('foreign Box<List> fails closed, zero-write', () async {
    final foreign =
        await Hive.openBox<List>(MusicLibraryStore.boxName);
    await foreign.put('keep', [1, 2]);
    expect(store.favorites, isEmpty);
    await store.toggleFavorite(track);
    expect(await store.createPlaylist('Favoritku'), isNull);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), [1, 2]);
  });

  test('junk values in a dynamic box read empty', () async {
    final box = await Hive.openBox<dynamic>(MusicLibraryStore.boxName);
    await box.put('favorites:default', 42);
    await box.put('playlists:default', 'not json');
    expect(store.favorites, isEmpty);
    expect(store.playlists, isEmpty);
  });

  test('closed box reads empty and writes are honest no-ops', () async {
    expect(store.favorites, isEmpty);
    expect(store.playlists, isEmpty);
    await store.toggleFavorite(track);
    expect(await store.createPlaylist('Favoritku'), isNull);
    expect(Hive.isBoxOpen(MusicLibraryStore.boxName), isFalse);
  });
}
