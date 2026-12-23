import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

void main() {
  test('pin129 echo library gate tanpa Kids, opt-in fail-closed utuh', () async {
    final librarySource = File(
      'lib/core/echo/echo_library.dart',
    ).readAsStringSync();
    expect(librarySource.contains('isKids'), isFalse);
    expect(librarySource.contains('kidsProfile'), isFalse);
    // Injector: wiring echoLibrary saja, bukan lyricsBlocked/hayase.
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    final libStart = injector.indexOf('final echoLibrary = EchoLibraryStore(');
    final libEnd = injector.indexOf(
      'sl.registerSingleton<EchoLibraryStore>(echoLibrary);',
    );
    expect(libStart, greaterThanOrEqualTo(0));
    expect(libEnd, greaterThan(libStart));
    final libWiring = injector.substring(libStart, libEnd);
    expect(libWiring.contains('isKids'), isFalse);
    expect(libWiring.contains('IncognitoMode.on'), isTrue);

    // Gate umur dihapus total: explicit/unknown tersimpan tetap
    // terlihat di library pengguna.
    EchoTrack track({bool explicit = false, bool unknown = false}) =>
        EchoTrack(
          extensionKey: 'repo@alpha',
          id: explicit ? 'x' : 'u',
          title: 'Song',
          artists: const ['Fixture Artist'],
          album: 'Fixture Album',
          durationMs: 180000,
          coverUrl: 'https://cdn.example.test/t.png',
          isExplicit: explicit,
          explicitUnknown: unknown,
          trackJson: const {'id': 't'},
        );
    final dir = await Directory.systemTemp.createTemp('echo129');
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    Hive.init(dir.path);
    await EchoLibraryStore.init();
    final store = EchoLibraryStore();
    addTearDown(store.dispose);
    await store.toggleFavorite(track(explicit: true));
    await store.toggleFavorite(track(unknown: true));
    expect(store.favorites, hasLength(2));
  });
}
