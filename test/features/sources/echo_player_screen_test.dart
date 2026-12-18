// Ronde 79 widget surface: the full Echo player renders
// cover/metadata/transport/rate/favorite/queue from the
// existing player + library, hides explicit metadata under
// a closed gate, shows the error retry, and opens from the
// mini-bar. Fakes/local fixtures only.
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
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/features/sources/echo_player_screen.dart';
import 'package:hutatsu/features/sources/echo_sources_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

EchoTrack _track(String id, {bool explicit = false}) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  album: 'Fixture Album',
  isExplicit: explicit,
  trackJson: {'id': id},
);

class _FakeManager extends EchoManager {
  _FakeManager()
    : super(dio: Dio(), androidSupported: false, nsfwAllowed: () => true);

  bool nsfw = true;
  var failResolves = 0;

  @override
  bool get nsfwAllowed => nsfw;
  @override
  String get currentProfileId => 'default';
  @override
  bool isTrackPlayable(EchoTrack track, String? profileId) =>
      !track.isExplicit || nsfw;
  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
  }) async {
    if (failResolves > 0) {
      failResolves--;
      throw StateError('resolve failed');
    }
    return [EchoStream(url: 'https://example.test/${track.id}.mp3')];
  }
}

class _FakeBackend implements EchoAudioBackend {
  final List<Duration> seeks = [];
  final List<double> rates = [];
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
  Future<void> seek(Duration position) async => seeks.add(position);
  @override
  Future<void> setRate(double rate) async => rates.add(rate);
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
  late _FakeManager manager;
  late _FakeBackend backend;
  var nsfwAllowed = true;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('echo_player_screen');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(EchoManager.boxName);
    await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    nsfwAllowed = true;
    library = EchoLibraryStore(nsfwAllowed: () => nsfwAllowed);
    manager = _FakeManager();
    backend = _FakeBackend();
    player = EchoPlayer(manager: manager, backend: backend);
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

  test('duration and rate formatting', () {
    expect(echoFormatDuration(Duration.zero), '0:00');
    expect(echoFormatDuration(const Duration(seconds: 65)), '1:05');
    expect(
      echoFormatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
    expect(echoFormatDuration(const Duration(seconds: -5)), '0:00');
    expect(echoFormatRate(1.0), '1x');
    expect(echoFormatRate(1.25), '1.25x');
    expect(echoFormatRate(0.5), '0.5x');
  });

  testWidgets('full player: metadata, transport, rate, favorite, queue', (
    tester,
  ) async {
    await tester.runAsync(
      () => player.playQueue([_track('a'), _track('b'), _track('c')], 0),
    );
    backend.durationCtrl.add(const Duration(minutes: 3));
    backend.positionCtrl.add(const Duration(seconds: 60));
    await pumpFull(tester);
    expect(find.text('Now playing'), findsOneWidget);
    expect(find.text('Song a'), findsWidgets);
    expect(find.text('Fixture Artist'), findsWidgets);
    expect(find.text('Fixture Album'), findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.text('1:00'), findsOneWidget);
    expect(find.text('3:00'), findsOneWidget);
    expect(find.text('Up next'), findsOneWidget);
    expect(find.text('Song b'), findsOneWidget);

    // Seek +10 / -10 through the backend.
    await tester.tap(find.byTooltip('Forward 10 seconds'));
    await tester.pump(const Duration(seconds: 16));
    expect(backend.seeks.last, const Duration(seconds: 70));
    await tester.tap(find.byTooltip('Back 10 seconds'));
    await tester.pump(const Duration(seconds: 16));
    expect(backend.seeks.last, const Duration(seconds: 60));

    // Rate cycles and reaches the backend.
    expect(find.text('Playback Speed 1x'), findsOneWidget);
    await tester.tap(find.text('Playback Speed 1x'));
    await tester.pump(const Duration(seconds: 16));
    expect(player.rate, 1.25);
    expect(backend.rates, [1.25]);
    expect(find.text('Playback Speed 1.25x'), findsOneWidget);

    // Favorite state renders from the local library (the
    // toggle write itself is ronde-76 library coverage; a
    // Hive write started in the fake-async zone never lands).
    expect(find.byTooltip('Add to favorites'), findsOneWidget);
    await tester.runAsync(() => library.toggleFavorite(_track('a')));
    await tester.pump();
    expect(find.byTooltip('Remove from favorites'), findsOneWidget);

    // Queue jump from Up next.
    await tester.tap(find.text('Song b'));
    await tester.pump(const Duration(seconds: 16));
    expect(player.current!.id, 'b');
    expect(find.text('2 of 3'), findsOneWidget);
  });

  testWidgets('explicit metadata is hidden under a closed gate', (
    tester,
  ) async {
    await tester.runAsync(
      () => player.playQueue([_track('x', explicit: true)], 0),
    );
    expect(player.current!.id, 'x');
    nsfwAllowed = false;
    manager.nsfw = false;
    await pumpFull(tester);
    expect(find.text('Song x'), findsNothing);
    expect(find.text('Fixture Artist'), findsNothing);
    expect(find.byTooltip('Play'), findsNothing);
    expect(find.text('Close'), findsOneWidget);
  });

  testWidgets('error state offers retry and recovers', (tester) async {
    manager.failResolves = 1;
    await tester.runAsync(() => player.playQueue([_track('a')], 0));
    expect(player.state, EchoPlaybackState.error);
    await pumpFull(tester);
    expect(find.text('This track could not be played.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(seconds: 16));
    expect(player.state, EchoPlaybackState.playing);
    expect(find.text('This track could not be played.'), findsNothing);
  });

  testWidgets('empty player shows no metadata and a way back', (
    tester,
  ) async {
    await pumpFull(tester);
    expect(find.text('Close'), findsOneWidget);
    expect(find.byTooltip('Play'), findsNothing);
  });

  testWidgets('mini-bar opens the full player', (tester) async {
    await tester.runAsync(
      () => library.saveQueue(
        [_track('a'), _track('b')],
        0,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      ),
    );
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
    expect(player.current!.id, 'a');
    expect(player.state, EchoPlaybackState.paused);
    await tester.tap(find.byTooltip('Open player'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Now playing'), findsOneWidget);
    expect(find.text('Up next'), findsOneWidget);
    // Restored queue is still paused in the full player:
    // nothing resolved or auto-played on open.
    expect(player.state, EchoPlaybackState.paused);
    expect(player.needsResolve, isTrue);
  });
}
