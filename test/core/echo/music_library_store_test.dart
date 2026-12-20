import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/echo/music_library_store.dart';

EchoTrack _track(
  String id, {
  String title = 'Lagu',
  bool explicit = false,
  bool explicitUnknown = false,
}) => EchoTrack(
  extensionKey: 'repo@ext',
  id: id,
  title: title,
  artists: const ['Artis'],
  album: 'Album',
  isExplicit: explicit,
  explicitUnknown: explicitUnknown,
  trackJson: const {'secretPayload': 'must-never-persist'},
);

void main() {
  late Directory dir;
  var profile = 'default';
  late MusicLibraryStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('music_library_test');
    Hive.init(dir.path);
    await MusicLibraryStore.init();
    profile = 'default';
    store = MusicLibraryStore(profileId: () => profile);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('favourites toggle and persist metadata only', () async {
    await store.toggleFavorite(_track('1'));
    expect(store.favorites.map((r) => r.id), ['1']);
    expect(store.isFavorite(_track('1')), isTrue);
    final raw = Hive.box(MusicLibraryStore.boxName).get('favorites:default');
    expect(raw, isA<String>());
    expect(raw as String, isNot(contains('secretPayload')));
    expect(raw, isNot(contains('must-never-persist')));
    await store.toggleFavorite(_track('1'));
    expect(store.favorites, isEmpty);
  });

  test('history heads with the latest play, dedupes, skips incognito',
      () async {
    await store.recordHistory(_track('1'), incognito: false);
    await store.recordHistory(_track('2'), incognito: false);
    await store.recordHistory(_track('1'), incognito: false);
    expect(store.history.map((r) => r.id), ['1', '2']);
    await store.recordHistory(_track('3'), incognito: true);
    expect(store.history.map((r) => r.id), ['1', '2']);
    await store.clearHistory();
    expect(store.history, isEmpty);
  });

  test('playlists create, add once, remove, delete', () async {
    final playlist = await store.createPlaylist('  Favoritku  ');
    expect(playlist, isNotNull);
    expect(playlist!.name, 'Favoritku');
    await store.addToPlaylist(playlist.id, _track('1'));
    await store.addToPlaylist(playlist.id, _track('1'));
    await store.addToPlaylist(playlist.id, _track('2'));
    expect(store.playlists.single.tracks.map((r) => r.id), ['1', '2']);
    await store.removeFromPlaylist(
      playlist.id,
      store.playlists.single.tracks.first,
    );
    expect(store.playlists.single.tracks.map((r) => r.id), ['2']);
    await store.deletePlaylist(playlist.id);
    expect(store.playlists, isEmpty);
    expect(await store.createPlaylist('   '), isNull);
  });

  test('library is per profile', () async {
    await store.toggleFavorite(_track('1'));
    profile = 'other';
    expect(store.favorites, isEmpty);
    await store.toggleFavorite(_track('2'));
    profile = 'default';
    expect(store.favorites.map((r) => r.id), ['1']);
  });

  test('downloads start empty (EA5/R80 not built yet)', () {
    expect(store.downloads, isEmpty);
  });

  test('gate filtering fails closed for explicit and Kids-unknown', () {
    final explicit = MusicTrackRef.fromTrack(_track('1', explicit: true));
    final unknown = MusicTrackRef.fromTrack(
      _track('2', explicitUnknown: true),
    );
    final clean = MusicTrackRef.fromTrack(_track('3'));
    expect(explicit.allowedUnder(nsfwAllowed: false, isKids: false), isFalse);
    expect(explicit.allowedUnder(nsfwAllowed: true, isKids: false), isTrue);
    expect(unknown.allowedUnder(nsfwAllowed: true, isKids: true), isFalse);
    expect(unknown.allowedUnder(nsfwAllowed: false, isKids: false), isTrue);
    expect(clean.allowedUnder(nsfwAllowed: false, isKids: true), isTrue);
  });

  test('session track replays instantly, saved ref alone does not', () async {
    await store.toggleFavorite(_track('1'));
    final ref = store.favorites.single;
    expect(store.sessionTrack(ref)?.id, '1');
    final fresh = MusicLibraryStore(profileId: () => profile);
    expect(fresh.sessionTrack(ref), isNull);
    expect(fresh.favorites.single.title, 'Lagu');
  });
}
