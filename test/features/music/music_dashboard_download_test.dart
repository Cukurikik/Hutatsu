import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/echo/builtin_librivox.dart';
import 'package:hutatsu/core/echo/echo_audio_download.dart';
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
  late Directory downloadDir;
  late _FakeBackend backend;
  late EchoPlayer player;
  late EchoAudioDownloadStore downloads;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dash_dl_test');
    downloadDir = Directory('${dir.path}/echo_downloads');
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
    downloads = EchoAudioDownloadStore(
      rootDir: () async => downloadDir,
      fetch: (uri) async => Stream.fromIterable([
        [0x49, 0x44, 0x33, ...List.filled(2048, 5)],
      ]),
    );
  });

  tearDown(() async {
    player.dispose();
    for (final unregister in <Future<void> Function()>[
      () async {
        if (sl.isRegistered<EchoPlayer>()) {
          await sl.unregister<EchoPlayer>();
        }
      },
      () async {
        if (sl.isRegistered<EchoManager>()) {
          await sl.unregister<EchoManager>();
        }
      },
      () async {
        if (sl.isRegistered<EchoLibraryStore>()) {
          await sl.unregister<EchoLibraryStore>();
        }
      },
      () async {
        if (sl.isRegistered<MusicLibraryStore>()) {
          await sl.unregister<MusicLibraryStore>();
        }
      },
    ]) {
      await unregister();
    }
    await Hive.close().timeout(
      const Duration(seconds: 5),
      onTimeout: () => <void>[],
    );
    await dir.delete(recursive: true);
  });

  testWidgets(
    'LibriVox book menu downloads chapters, downloads section '
    'plays offline file, delete removes it',
    (tester) async {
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
            librivoxSectionsLoader: (bookId) async =>
                [_chapter(1), _chapter(2)],
            audioDownloadStore: downloads,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the book row menu and choose Download (Unduh).
      await tester.scrollUntilVisible(
        find.text('Pride and Prejudice'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final bookRow = find.ancestor(
        of: find.text('Pride and Prejudice').first,
        matching: find.byType(ListTile),
      );
      await tester.ensureVisible(bookRow);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: bookRow,
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Unduh'), findsOneWidget);
      await tester.tap(find.text('Unduh'));
      // The download does real file IO from the fake-async zone:
      // alternate real waits with pumps so each IO step lands.
      for (var i = 0; i < 40 && downloads.records.length < 2; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      // Both chapters landed on disk and in the store.
      expect(downloads.records, hasLength(2));
      for (final record in downloads.records) {
        final file = File('${downloadDir.path}/${record.fileName}');
        expect(file.existsSync(), isTrue);
        expect(file.lengthSync(), record.bytes);
      }

      // Downloads section lists the chapters; tapping one plays
      // the local file, not the https stream.
      await tester.scrollUntilVisible(
        find.text('1. Chapter 1'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('1. Chapter 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1. Chapter 1'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 600));
      expect(backend.opened, isNotEmpty);
      expect(backend.opened.last, startsWith('file://'));
      expect(player.state, EchoPlaybackState.playing);
      expect(player.current?.title, '1. Chapter 1');

      unawaited(player.stop());
      await tester.pump(const Duration(milliseconds: 600));

      // Delete chapter 1: row, record and file all go.
      final chapterRow = find.ancestor(
        of: find.text('1. Chapter 1').last,
        matching: find.byType(ListTile),
      );
      await tester.ensureVisible(chapterRow);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: chapterRow,
          matching: find.byIcon(Icons.delete_outline_rounded),
        ),
      );
      for (var i = 0; i < 40 && downloads.records.length > 1; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(downloads.records, hasLength(1));
      expect(downloads.records.single.title, '2. Chapter 2');
      expect(find.text('2. Chapter 2'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 600));
    },
  );
}
