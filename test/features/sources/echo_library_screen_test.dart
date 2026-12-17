// Ronde 76 widget surface: the Echo screen shows the local
// library (favorites/playlists/history), restores the
// persisted queue paused, and exposes shuffle/repeat/queue
// controls. Manager, player backend and library are fakes/
// local fixtures; no extension code runs.
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/features/sources/echo_sources_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

EchoTrack _track(String id) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  isExplicit: false,
  trackJson: {'id': id},
);

class _FakeManager extends EchoManager {
  _FakeManager()
    : super(dio: Dio(), androidSupported: false, nsfwAllowed: () => true);

  @override
  String get currentProfileId => 'default';
  @override
  bool isTrackPlayable(EchoTrack track, String? profileId) => true;
  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
  }) async => [EchoStream(url: 'https://example.test/${track.id}.mp3')];
}

class _FakeBackend implements EchoAudioBackend {
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Stream<bool> get completed => completedCtrl.stream;
  @override
  Stream<Duration> get position => positionCtrl.stream;
  @override
  Stream<Duration> get duration => durationCtrl.stream;
  @override
  Future<void> dispose() async {
    await completedCtrl.close();
    await positionCtrl.close();
    await durationCtrl.close();
  }
}

void main() {
  late Directory dir;
  late EchoLibraryStore library;
  late EchoPlayer player;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('echo_screen');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(EchoManager.boxName);
    await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    library = EchoLibraryStore(nsfwAllowed: () => true);
    final manager = _FakeManager();
    player = EchoPlayer(manager: manager, backend: _FakeBackend());
    await sl.reset();
    sl.registerSingleton<EchoManager>(manager);
    sl.registerSingleton<EchoLibraryStore>(library);
    sl.registerSingleton<EchoPlayer>(player);
  });

  tearDown(() async {
    player.dispose();
    await sl.reset();
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: EchoSourcesScreen(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('library sections render seeded favorites/playlists/history',
      (tester) async {
    await tester.runAsync(() async {
      await library.toggleFavorite(_track('a'));
      await library.createPlaylist('Gym', tracks: [_track('b')]);
      await library.recordHistory(_track('c'));
    });
    await pumpScreen(tester);
    expect(find.text('Music library'), findsOneWidget);
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('Song a'), findsOneWidget);
    expect(find.text('Gym'), findsOneWidget);
    expect(find.text('Song b'), findsOneWidget);
    expect(find.text('Listening history'), findsOneWidget);
    expect(find.text('Song c'), findsOneWidget);
  });

  testWidgets('persisted queue restores paused with shuffle/repeat/queue',
      (tester) async {
    await tester.runAsync(
      () => library.saveQueue(
        [_track('a'), _track('b')],
        0,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      ),
    );
    await pumpScreen(tester);
    expect(player.current!.id, 'a');
    expect(player.state, EchoPlaybackState.paused);
    expect(find.byIcon(Icons.shuffle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.repeat_rounded), findsOneWidget);
    expect(find.byIcon(Icons.queue_music_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.shuffle_rounded));
    await tester.pump();
    expect(player.shuffle, isTrue);
    await tester.tap(find.byIcon(Icons.repeat_rounded));
    await tester.pump();
    expect(player.repeat, EchoRepeatMode.all);
    await tester.tap(find.byIcon(Icons.queue_music_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Queue'), findsWidgets);
    expect(find.text('Song b'), findsOneWidget);
    expect(find.text('Clear upcoming'), findsOneWidget);
  });
}
