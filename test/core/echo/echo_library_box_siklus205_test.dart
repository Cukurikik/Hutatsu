import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack track(String id) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  album: 'Fixture Album',
  durationMs: 180000,
  coverUrl: 'https://cdn.example.test/$id.png',
  trackJson: {'id': id},
);

void main() {
  late Directory dir;
  var incognito = false;
  EchoLibraryStore store() => EchoLibraryStore(
    incognito: () => incognito,
  );
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('echolib205');
    Hive.init(dir.path);
    incognito = false;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign box fail-closed zero-write', () async {
    final foreign = await Hive.openBox<String>(EchoLibraryStore.boxName);
    await foreign.put('sentinel', 'keep');
    final s = store();
    expect(s.favorites, isEmpty);
    expect(await s.toggleFavorite(track('a')), isNull);
    expect(foreign.length, 1);
    expect(foreign.get('sentinel'), 'keep');
  });

  test('Object? box readable writable', () async {
    await Hive.openBox<Object?>(EchoLibraryStore.boxName);
    final s = store();
    expect(await s.toggleFavorite(track('a')), isTrue);
    expect(store().favorites.map((t) => t.id), ['a']);
  });

  test('Object box readable writable', () async {
    await Hive.openBox<Object>(EchoLibraryStore.boxName);
    final s = store();
    expect(await s.toggleFavorite(track('a')), isTrue);
    expect(store().favorites.map((t) => t.id), ['a']);
  });

  test('mistyped payload default empty then overwritten', () async {
    final box = await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    final s = store();
    expect(await s.toggleFavorite(track('a')), isTrue);
    await box.put(box.keys.first, 'junk');
    expect(store().favorites, isEmpty);
    expect(await store().toggleFavorite(track('b')), isTrue);
    expect(store().favorites.map((t) => t.id), ['b']);
  });

  test('closed box empty, write reopens, incognito holds', () async {
    expect(store().favorites, isEmpty);
    incognito = true;
    expect(await store().toggleFavorite(track('a')), isNull);
    incognito = false;
    expect(await store().toggleFavorite(track('a')), isTrue);
    expect(store().favorites.map((t) => t.id), ['a']);
  });
}
