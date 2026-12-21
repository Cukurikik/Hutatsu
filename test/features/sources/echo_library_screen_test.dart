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
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/features/sources/echo_sources_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

EchoTrack _track(String id,
    {bool explicit = false, bool unknown = false}) => EchoTrack(
  extensionKey: 'repo@alpha',
  id: id,
  title: 'Song $id',
  artists: const ['Fixture Artist'],
  isExplicit: explicit,
  explicitUnknown: unknown,
  trackJson: {'id': id},
);

class _FakeManager extends EchoManager {
  _FakeManager()
    : super(dio: Dio(), androidSupported: false, nsfwAllowed: () => true);

  String profile = 'default';
  bool nsfw = true;
  bool identity = true;

  @override
  bool get nsfwAllowed => nsfw;
  @override
  bool get identityLoaded => identity;
  @override
  String get currentProfileId => profile;
  @override
  Future<List<EchoTrack>> search(String query) async => [
    _track('a'),
    _track('x', explicit: true),
  ];
  @override
  bool isTrackPlayable(EchoTrack track, String? profileId,
      {String? viewerIdentity}) => true;
  @override
  Future<List<EchoStream>> resolveStreams(
    EchoTrack track, {
    String? profileId,
    String? viewerIdentity,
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
  Future<void> setRate(double rate) async {}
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

  final List<String> eqChains = [];

  @override
  Future<void> setEqChain(String chain) async => eqChains.add(chain);
  @override
  Future<void> setVolume(double volume) async {}
}

void main() {
  late Directory dir;
  late EchoLibraryStore library;
  late EchoPlayer player;
  late _FakeManager manager;
  late _FakeBackend backend;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('echo_screen');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(EchoManager.boxName);
    await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    library = EchoLibraryStore();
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
    // T7: seeded favorites/history surface personal radio.
    expect(find.text('Personal radio'), findsOneWidget);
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
  testWidgets('queue re-restores on profile change; incognito hides it',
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
    expect(find.byTooltip('Play'), findsOneWidget);
    expect(find.byTooltip('Next'), findsOneWidget);
    // Profile switch stops the player; the screen restores the
    // (new profile's) saved queue paused instead of staying empty.
    await tester.runAsync(() => player.stop(clearPersistedQueue: false));
    manager.profile = 'other-1';
    manager.handleProfileContextChanged();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(player.current!.id, 'a');
    expect(player.state, EchoPlaybackState.paused);
    // Incognito clears the restored queue from memory and does
    // not restore again until it ends.
    IncognitoMode.notifier.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(player.current, isNull);
    IncognitoMode.notifier.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(player.current!.id, 'a');
    expect(player.state, EchoPlaybackState.paused);
  });

  testWidgets('library render is capped with see-more', (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 60; i++) {
        await library.toggleFavorite(_track('f$i'));
      }
    });
    await pumpScreen(tester);
    // Favorites are newest-first: f59 renders, the tail beyond
    // the first page does not build until see-more.
    expect(find.text('Song f59'), findsOneWidget);
    expect(find.text('Song f0'), findsNothing);
    expect(find.text('See more'), findsWidgets);
  });

  testWidgets('playlist picker is a scrollable list with autofocus',
      (tester) async {
    await tester.runAsync(() async {
      await library.toggleFavorite(_track('a'));
      for (var i = 0; i < 30; i++) {
        await library.createPlaylist('Mix $i');
      }
    });
    await pumpScreen(tester);
    final menu = find.byTooltip('More').first;
    await tester.ensureVisible(menu);
    await tester.pump();
    await tester.tap(menu);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Add to playlist'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Add to playlist'), findsWidgets);
    final pickerList = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(ListView),
    );
    expect(pickerList, findsOneWidget);
    final tiles = tester.widgetList<ListTile>(
      find.descendant(of: pickerList, matching: find.byType(ListTile)),
    );
    expect(tiles.first.autofocus, isTrue);
  });


  testWidgets('fix2 MEDIUM-5: search explicit stays, profile clears',
      (tester) async {
    await pumpScreen(tester);
    await tester.enterText(find.byType(TextField).first, 'song');
    await tester.tap(find.text('Search'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Song a'), findsOneWidget);
    expect(find.text('Song x'), findsOneWidget);
    // 18+ toggle off: explicit search result stays — no age
    // gate (owner 2026-12-20).
    manager.nsfw = false;
    manager.handleNsfwGateClosed();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Song x'), findsOneWidget);
    expect(find.text('Song a'), findsOneWidget);
    // Profile changes: stale search results clear entirely.
    manager.profile = 'other-1';
    manager.handleProfileContextChanged();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Song a'), findsNothing);
  });

  testWidgets('fix2 MEDIUM-7: aggregate render cap + tick memo',
      (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 60; i++) {
        await library.toggleFavorite(_track('f$i'));
        await library.recordHistory(_track('h$i'));
      }
      for (var p = 0; p < 30; p++) {
        await library.createPlaylist(
          'Mix $p',
          tracks: [for (var i = 0; i < 60; i++) _track('p${p}t$i')],
        );
      }
    });
    await pumpScreen(tester);
    final rows = tester.widgetList<ListTile>(find.byType(ListTile)).length;
    expect(rows, lessThanOrEqualTo(125));
    expect(find.text('See more'), findsWidgets);
    // Position tick rebuild must not re-parse the library:
    // memoised getters return identical instances.
    final playlistsBefore = library.playlists;
    final historyBefore = library.history;
    final favoritesBefore = library.favorites;
    backend.positionCtrl.add(const Duration(seconds: 1));
    await tester.pump();
    expect(identical(playlistsBefore, library.playlists), isTrue);
    expect(identical(historyBefore, library.history), isTrue);
    expect(identical(favoritesBefore, library.favorites), isTrue);
  });

  testWidgets('fix2 LOW: identity reopen restores all-gated queue',
      (tester) async {
    await tester.runAsync(
      () => library.saveQueue(
        [_track('x', unknown: true)],
        0,
        shuffle: false,
        repeat: EchoRepeatMode.off,
      ),
    );
    await pumpScreen(tester);
    expect(player.current!.id, 'x');
    expect(player.state, EchoPlaybackState.paused);
    manager.identity = false;
    manager.handleNsfwGateClosed();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(player.current, isNull);
    expect(player.hiddenCount, 1);
    expect(find.text('Song x'), findsNothing);
    manager.identity = true;
    manager.handleNsfwGateReopened();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(player.current!.id, 'x');
    expect(player.state, EchoPlaybackState.paused);
    expect(player.queue.map((t) => t.id), ['x']);
  });


}
