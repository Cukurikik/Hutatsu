// EA3 player audio tuntas: media-session mapping
// (background/lockscreen/notification transport), queue
// drag reorder, TV remote media keys, and republishing
// on seek/mode/queue edits. Fakes/local fixtures only;
// the physical-device lockscreen stays a device gate.
import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/features/sources/echo_player_screen.dart';
import 'package:hutatsu/features/tts/system_tts.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

EchoTrack _track(String id, {String? coverUrl, int? durationMs}) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  album: 'Fixture Album',
  coverUrl: coverUrl,
  durationMs: durationMs,
  trackJson: {'id': id},
);

class _FakeManager extends EchoManager {
  _FakeManager()
    : super(dio: Dio(), androidSupported: false, nsfwAllowed: () => true);

  @override
  bool get nsfwAllowed => true;
  @override
  String get currentProfileId => 'default';
  @override
  bool isTrackPlayable(
    EchoTrack track,
    String? profileId, {
    String? viewerIdentity,
  }) => true;
  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
    String? viewerIdentity,
  }) async => [EchoStream(url: 'https://example.test/${track.id}.mp3')];
}

class _FakeBackend implements EchoAudioBackend {
  final List<Duration> seeks = [];
  var plays = 0;
  var pauses = 0;
  final completedCtrl = StreamController<bool>.broadcast();
  final positionCtrl = StreamController<Duration>.broadcast();
  final durationCtrl = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async {}
  @override
  Future<void> play() async => plays++;
  @override
  Future<void> pause() async => pauses++;
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async => seeks.add(position);
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> setEqChain(String chain) async {}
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
  group('EA3 media-session mapping', () {
    test('playing: transport, seek actions, speed, modes, queue index', () {
      final state = echoMusicPlaybackState(
        state: EchoPlaybackState.playing,
        position: const Duration(seconds: 42),
        speed: 1.5,
        shuffle: true,
        repeat: EchoRepeatMode.one,
        queueIndex: 2,
        isLive: false,
      );
      expect(state.playing, isTrue);
      expect(state.processingState, AudioProcessingState.ready);
      expect(state.controls.map((c) => c.action), [
        MediaAction.skipToPrevious,
        MediaAction.pause,
        MediaAction.skipToNext,
        MediaAction.stop,
      ]);
      expect(state.systemActions, contains(MediaAction.seek));
      expect(state.updatePosition, const Duration(seconds: 42));
      expect(state.speed, 1.5);
      expect(state.shuffleMode, AudioServiceShuffleMode.all);
      expect(state.repeatMode, AudioServiceRepeatMode.one);
      expect(state.queueIndex, 2);
    });

    test('paused pins speed 0; live has no seek; error is honest', () {
      final paused = echoMusicPlaybackState(
        state: EchoPlaybackState.paused,
        position: const Duration(seconds: 9),
        speed: 2,
        shuffle: false,
        repeat: EchoRepeatMode.all,
        queueIndex: 0,
        isLive: true,
      );
      expect(paused.playing, isFalse);
      expect(paused.speed, 0);
      expect(paused.systemActions, isEmpty);
      expect(paused.repeatMode, AudioServiceRepeatMode.all);
      expect(
        paused.controls.map((c) => c.action),
        contains(MediaAction.play),
      );
      final error = echoMusicPlaybackState(
        state: EchoPlaybackState.error,
        position: Duration.zero,
        speed: 1,
        shuffle: false,
        repeat: EchoRepeatMode.off,
        queueIndex: -1,
        isLive: false,
      );
      expect(error.processingState, AudioProcessingState.error);
      expect(error.queueIndex, isNull);
    });

    test('media item: incognito generic, unsafe cover dropped, '
        'backend duration wins', () {
      final track = _track(
        'a',
        coverUrl: 'https://cdn.example.test/c.png?token=secret',
        durationMs: 1000,
      );
      final item = echoMusicMediaItem(
        track,
        incognito: false,
        backendDuration: const Duration(minutes: 3),
      );
      expect(item.title, 'Song a');
      expect(item.duration, const Duration(minutes: 3));
      expect(item.artUri, isNull);
      final safe = echoMusicMediaItem(
        _track('b', coverUrl: 'https://cdn.example.test/c.png'),
        incognito: false,
      );
      expect(safe.artUri, isNotNull);
      final generic = echoMusicMediaItem(track, incognito: true);
      expect(generic.title, 'Hutatsu');
      expect(generic.artist, isNull);
      expect(generic.artUri, isNull);
      expect(generic.id, isNot(contains('a')));
    });

    test('task swipe keeps playing music, stops paused/TTS', () {
      expect(
        echoKeepPlayingOnTaskRemoved(musicActive: true, playing: true),
        isTrue,
      );
      expect(
        echoKeepPlayingOnTaskRemoved(musicActive: true, playing: false),
        isFalse,
      );
      expect(
        echoKeepPlayingOnTaskRemoved(musicActive: false, playing: true),
        isFalse,
      );
    });
    test('queue occurrence ids unique, incognito included', () {
      final a = echoMusicMediaItem(
        _track('a'),
        incognito: true,
        queueEntryId: 1,
      );
      final b = echoMusicMediaItem(
        _track('a'),
        incognito: true,
        queueEntryId: 2,
      );
      expect(a.id, isNot(b.id));
      expect(a.title, 'Hutatsu');
      expect(a.artist, isNull);
      final c = echoMusicMediaItem(
        _track('a'),
        incognito: false,
        queueEntryId: 1,
      );
      final d = echoMusicMediaItem(
        _track('a'),
        incognito: false,
        queueEntryId: 2,
      );
      expect(c.id, isNot(d.id));
    });
  });

  group('EA3 player surface', () {
    late Directory dir;
    late EchoLibraryStore library;
    late EchoPlayer player;
    late _FakeManager manager;
    late _FakeBackend backend;
    var publishes = 0;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('echo_ea3');
      Hive.init(dir.path);
      await Hive.openBox<dynamic>(EchoManager.boxName);
      await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
      library = EchoLibraryStore(nsfwAllowed: () => true);
      manager = _FakeManager();
      backend = _FakeBackend();
      publishes = 0;
      player = EchoPlayer(
        manager: manager,
        backend: backend,
        onPublish: (_, _) => publishes++,
      );
      await sl.reset();
      sl.registerSingleton<EchoManager>(manager);
      sl.registerSingleton<EchoLibraryStore>(library);
      sl.registerSingleton<EchoPlayer>(player);
    });

    tearDown(() async {
      IncognitoMode.notifier.value = false;
      player.dispose();
      await sl.reset();
      await Hive.deleteFromDisk();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    Future<void> pumpFull(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2600);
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
          home: EchoPlayerScreen(),
        ),
      );
      await tester.pump();
    }

    test('seek/mode/queue edits republish to the session', () async {
      await player.playQueue([_track('a'), _track('b'), _track('c')], 0);
      backend.durationCtrl.add(const Duration(minutes: 3));
      await Future<void>.delayed(Duration.zero);
      var before = publishes;
      player.setShuffle(true);
      expect(publishes, greaterThan(before));
      before = publishes;
      player.setRepeat(EchoRepeatMode.all);
      expect(publishes, greaterThan(before));
      before = publishes;
      player.moveInQueue(2, 1);
      expect(publishes, greaterThan(before));
      expect(player.queueEntryIds.length, 3);
      before = publishes;
      await player.seek(const Duration(seconds: 30));
      expect(publishes, greaterThan(before));
    });

    testWidgets('upcoming queue drags by handle, current stays', (
      tester,
    ) async {
      await tester.runAsync(
        () => player.playQueue(
          [_track('a'), _track('b'), _track('c'), _track('d')],
          0,
        ),
      );
      await pumpFull(tester);
      final handles = find.byIcon(Icons.drag_handle_rounded);
      expect(handles, findsNWidgets(3));
      await tester.drag(handles.first, const Offset(0, 140));
      await tester.pumpAndSettle();
      expect(player.current?.id, 'a');
      expect(player.queue.map((t) => t.id).toList(), isNot(['a', 'b', 'c', 'd']));
      expect(
        player.queue.indexWhere((t) => t.id == 'b'),
        greaterThan(1),
      );
    });

    testWidgets('TV remote media keys drive transport', (tester) async {
      sl.registerSingleton<AppMode>(const AppMode(isTv: true));
      await tester.runAsync(
        () => player.playQueue([_track('a'), _track('b')], 0),
      );
      backend.durationCtrl.add(const Duration(minutes: 3));
      await pumpFull(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackNext);
      await tester.pump(const Duration(milliseconds: 100));
      expect(player.current?.id, 'b');
      await tester.sendKeyEvent(LogicalKeyboardKey.mediaPause);
      await tester.pump(const Duration(milliseconds: 100));
      expect(player.isPlaying, isFalse);
      expect(backend.pauses, greaterThan(0));
    });
  });
}
