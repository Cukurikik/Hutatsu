import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/echo/builtin_librivox.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/echo/music_library_store.dart';
import 'package:hutatsu/features/music/music_dashboard_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _FakeBackend implements EchoAudioBackend {
  final List<String> opened = [];
  final _completed = StreamController<bool>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async => opened.add(stream.url);
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> setEqChain(String chain) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Stream<bool> get completed => _completed.stream;
  @override
  Stream<Duration> get position => _position.stream;
  @override
  Stream<Duration> get duration => _duration.stream;
  @override
  Future<void> dispose() async {
    await _completed.close();
    await _position.close();
    await _duration.close();
  }
}

EchoTrack _book() => const EchoTrack(
  extensionKey: builtinLibrivoxExtensionKey,
  id: 'book:253',
  title: 'Pride and Prejudice',
  artists: ['Jane Austen'],
  album: 'LibriVox',
  trackJson: {'bookId': '253', 'streamUrl': 'https://example.com/ch1.mp3'},
);

EchoTrack _bookN(int n) => EchoTrack(
  extensionKey: builtinLibrivoxExtensionKey,
  id: 'book:$n',
  title: 'Book $n',
  artists: const ['Author'],
  album: 'LibriVox',
  trackJson: {'bookId': '$n', 'streamUrl': 'https://example.com/b$n.mp3'},
);


EchoTrack _chapter(int n) => EchoTrack(
  extensionKey: builtinLibrivoxExtensionKey,
  id: 'section:$n',
  title: '$n. Chapter $n',
  artists: const ['Jane Austen'],
  album: 'Pride and Prejudice',
  trackJson: {'bookId': '253', 'streamUrl': 'https://example.com/ch$n.mp3'},
);

void main() {
  late Directory dir;
  late _FakeBackend backend;
  late EchoPlayer player;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('librivox_test');
    Hive.init(dir.path);
    await MusicLibraryStore.init();
    await EchoLibraryStore.init();
    if (!sl.isRegistered<EchoLibraryStore>()) {
      sl.registerSingleton<EchoLibraryStore>(EchoLibraryStore());
    }
    if (!sl.isRegistered<MusicLibraryStore>()) {
      sl.registerSingleton<MusicLibraryStore>(
        MusicLibraryStore(profileId: () => 'default'),
      );
    }
    final manager = EchoManager(
      dio: Dio(),
      identityLoaded: () => true,
      isGuest: () => true,
    );
    backend = _FakeBackend();
    player = EchoPlayer(manager: manager, backend: backend);
    if (!sl.isRegistered<EchoManager>()) {
      sl.registerSingleton<EchoManager>(manager);
    }
    if (!sl.isRegistered<EchoPlayer>()) {
      sl.registerSingleton<EchoPlayer>(player);
    }
  });

  tearDown(() async {
    player.dispose();
    if (sl.isRegistered<EchoPlayer>()) {
      await sl.unregister<EchoPlayer>();
    }
    if (sl.isRegistered<EchoManager>()) {
      await sl.unregister<EchoManager>();
    }
    if (sl.isRegistered<EchoLibraryStore>()) {
      await sl.unregister<EchoLibraryStore>();
    }
    if (sl.isRegistered<MusicLibraryStore>()) {
      await sl.unregister<MusicLibraryStore>();
    }
    await Hive.close().timeout(
      const Duration(seconds: 5),
      onTimeout: () => <void>[],
    );
    await dir.delete(recursive: true);
  });

  testWidgets('librivox shelf book tap queues chapters, next walks', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MusicDashboardScreen(
          radioLoader: () async => const [],
          radioSearchLoader: (query) async => const [],
          librivoxLoader: () async => [_book()],
          librivoxSearchLoader: (query) async =>
              filterBuiltinLibrivoxBooks([_book()], query),
          librivoxSectionsLoader: (bookId) async {
            expect(bookId, '253');
            return [_chapter(1), _chapter(2)];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Pride and Prejudice'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('LibriVox'), findsWidgets);
    final row = find.ancestor(
      of: find.text('Pride and Prejudice').first,
      matching: find.byType(ListTile),
    );
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    // Audio-session yield is bounded at 3s in tests.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 600));
    expect(backend.opened, contains('https://example.com/ch1.mp3'));
    expect(player.state, EchoPlaybackState.playing);
    expect(player.current?.title, '1. Chapter 1');

    await player.next();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 600));
    expect(player.current?.title, '2. Chapter 2');
    expect(backend.opened, contains('https://example.com/ch2.mp3'));

    unawaited(player.stop());
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('librivox see more appends next page, then ends', (
    tester,
  ) async {
    final offsets = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MusicDashboardScreen(
          radioLoader: () async => const [],
          radioSearchLoader: (query) async => const [],
          librivoxLoader: () async => [
            for (var i = 1; i <= builtinLibrivoxPageSize; i++)
              _bookN(i),
          ],
          librivoxPageLoader: (offset) async {
            offsets.add(offset);
            // Overlap one book, then a short page ends it.
            return [_bookN(builtinLibrivoxPageSize), _bookN(99)];
          },
          librivoxSearchLoader: (query) async => const [],
          librivoxSectionsLoader: (bookId) async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final seeMore = find.text(
      lookupAppLocalizations(const Locale('id')).watchSeeMore,
    );
    await tester.scrollUntilVisible(
      seeMore,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(seeMore);
    await tester.pumpAndSettle();
    await tester.tap(seeMore);
    await tester.pumpAndSettle();
    expect(offsets, [builtinLibrivoxPageSize]);
    await tester.scrollUntilVisible(
      find.text('Book 99'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Book 99'), findsWidgets);
    // Short page: no further see-more button.
    expect(seeMore, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 600));
  });
  testWidgets('librivox search see more appends next page', (
    tester,
  ) async {
    final calls = <(String, int)>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MusicDashboardScreen(
          radioLoader: () async => const [],
          radioSearchLoader: (query) async => const [],
          librivoxLoader: () async => const [],
          librivoxSearchLoader: (query) async => [
            for (var i = 1; i <= builtinLibrivoxSearchPageSize; i++)
              _bookN(i),
          ],
          librivoxSearchPageLoader: (query, offset) async {
            calls.add((query, offset));
            // Overlap one book, then a short page ends it.
            return [_bookN(builtinLibrivoxSearchPageSize), _bookN(99)];
          },
          librivoxSectionsLoader: (bookId) async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'the');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cari'));
    await tester.pumpAndSettle();
    final seeMore = find.text(
      'LibriVox \u00b7 '
      '${lookupAppLocalizations(const Locale('id')).watchSeeMore}',
    );
    await tester.scrollUntilVisible(
      seeMore,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(seeMore);
    await tester.pumpAndSettle();
    await tester.tap(seeMore);
    await tester.pumpAndSettle();
    expect(calls, [('the', builtinLibrivoxSearchPageSize)]);
    await tester.scrollUntilVisible(
      find.text('Book 99'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Book 99'), findsWidgets);
    // Overlap from the next page never duplicates a result,
    // and the short page ends the search list.
    expect(find.text('Book 20'), findsOneWidget);
    expect(seeMore, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 600));
  });
}
